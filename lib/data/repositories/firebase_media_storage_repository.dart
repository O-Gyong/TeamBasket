import 'dart:math';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:team_basket/domain/entities/media_item.dart';
import 'package:team_basket/domain/repositories/media_storage_repository.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Storage 업로더 함수 시그니처 (테스트 주입용).
typedef StorageBytesUploader = Future<String> Function(
  String storagePath,
  Uint8List bytes,
  String contentType,
);

/// 현재 열린 팀 ID를 돌려주는 함수 (팀이 없으면 `null`).
typedef TeamIdProvider = String? Function();

/// 팀별 업로드 경로 `teams/<teamId>/image/<timestamp>_<0~999>.<ext>`를 생성합니다.
///
/// 파일명 규칙은 원본 `media.js`와 같고 `teams/<teamId>/` 접두어만 붙습니다
/// (`docs/team-data-design.md` 8장).
String buildStorageImagePath(
  String originalName, {
  required String teamId,
  DateTime? now,
  int? randomSuffix,
}) {
  final ts = (now ?? DateTime.now()).millisecondsSinceEpoch;
  final rand = randomSuffix ?? Random().nextInt(1000);
  final dotIdx = originalName.lastIndexOf('.');
  var ext = 'jpg';
  if (dotIdx != -1 && dotIdx < originalName.length - 1) {
    final candidate = originalName.substring(dotIdx + 1).trim().toLowerCase();
    if (RegExp(r'^[a-z0-9]{1,8}$').hasMatch(candidate)) {
      ext = candidate;
    }
  }
  return 'teams/$teamId/image/${ts}_$rand.$ext';
}

/// Web + Android 공통 이미지 바이트 리사이즈/압축 (`dart:io` 미사용).
/// 원본 `media.js` 기준: 최대 가로/세로 1920px, JPEG 품질 90%.
Uint8List compressImageBytes(
  Uint8List bytes, {
  int maxDimension = 1920,
  int quality = 90,
}) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;

    img.Image processed = decoded;
    if (decoded.width > maxDimension || decoded.height > maxDimension) {
      if (decoded.width >= decoded.height) {
        processed = img.copyResize(
          decoded,
          width: maxDimension,
          interpolation: img.Interpolation.linear,
        );
      } else {
        processed = img.copyResize(
          decoded,
          height: maxDimension,
          interpolation: img.Interpolation.linear,
        );
      }
    }

    return Uint8List.fromList(img.encodeJpg(processed, quality: quality));
  } catch (_) {
    return bytes;
  }
}

/// Firebase Storage(`teams/<teamId>/image/*`) 기반 [MediaStorageRepository] 구현체.
///
/// 업로드 시점의 팀은 [TeamIdProvider]로 받습니다. 팀이 열려 있지 않으면 업로드하지 않고
/// [StateError]를 던집니다. 레거시 `image/` 경로에는 새로 업로드하지 않습니다.
class FirebaseMediaStorageRepository implements MediaStorageRepository {
  FirebaseMediaStorageRepository({
    required this._teamIdProvider,
    this._storage,
    this._uploader,
    ImagePicker? picker,
  }) : _picker = picker ?? ImagePicker();

  final TeamIdProvider _teamIdProvider;
  final FirebaseStorage? _storage;
  final StorageBytesUploader? _uploader;
  final ImagePicker _picker;

  @override
  Future<List<MediaItem>> pickImages() async {
    final files = await _picker.pickMultiImage(
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 90,
    );
    final items = <MediaItem>[];
    for (final file in files) {
      final rawBytes = await file.readAsBytes();
      final compressed = compressImageBytes(rawBytes);
      items.add(MediaItem(type: 'image', name: file.name, bytes: compressed));
    }
    return items;
  }

  @override
  Future<List<MediaItem>> uploadMediaItems(List<MediaItem> items) async {
    final result = <MediaItem>[];
    String? teamId;

    for (final item in items) {
      if (!item.needsUpload) {
        if (item.hasRemoteUrl) {
          result.add(item.copyWith(clearBytes: true));
        }
        continue;
      }

      final compressed = compressImageBytes(item.bytes!);
      teamId ??= _requireTeamId();
      final path = buildStorageImagePath(item.name, teamId: teamId);
      final url = await _uploadBytes(path, compressed, 'image/jpeg');

      result.add(MediaItem(type: item.type, url: url, name: item.name));
    }

    return result;
  }

  String _requireTeamId() {
    final teamId = _teamIdProvider()?.trim();
    if (teamId == null || teamId.isEmpty) {
      throw StateError('팀이 열려 있지 않아 이미지를 업로드할 수 없습니다.');
    }
    return teamId;
  }

  Future<String> _uploadBytes(
    String storagePath,
    Uint8List bytes,
    String contentType,
  ) async {
    if (_uploader != null) {
      return _uploader(storagePath, bytes, contentType);
    }
    final storage = _storage ?? FirebaseStorage.instance;
    final ref = storage.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    return ref.getDownloadURL();
  }
}
