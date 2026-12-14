import 'package:team_basket/domain/entities/media_item.dart';

/// 이미지 선택 및 원격 스토리지 업로드 도메인 Repository 인터페이스.
abstract interface class MediaStorageRepository {
  Future<List<MediaItem>> pickImages();

  Future<List<MediaItem>> uploadMediaItems(List<MediaItem> items);
}
