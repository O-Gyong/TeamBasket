import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:team_basket/domain/entities/entities.dart';

/// 팀 데이터 항목 하나의 쓰기 요청.
class TeamItemWrite {
  const TeamItemWrite.create({
    required this.id,
    required this.data,
    required int this.sortOrder,
  }) : isNew = true;

  const TeamItemWrite.update({required this.id, required this.data})
    : isNew = false,
      sortOrder = null;

  /// 문서 ID (= 항목 `id`).
  final String id;

  /// 항목 고유 필드 (`toFirestoreJson()` 결과, 미디어 정리 완료).
  final Map<String, dynamic> data;

  /// 새 문서 생성 여부. `false`면 기존 문서의 작성자·생성 시각·정렬 순서를 보존합니다.
  final bool isNew;

  /// 새 문서의 정렬 순서.
  final int? sortOrder;
}

/// 팀 데이터(`teams/{teamId}/{collection}/{itemId}`) 원격 데이터소스 추상 인터페이스.
abstract interface class TeamRemoteDataSource {
  /// 새 문서에 쓸 자동 ID.
  String newDocumentId();

  /// [teamId] 팀 [key] 컬렉션의 항목을 실시간으로 구독합니다.
  ///
  /// 각 항목은 [normalizeRemoteItem]으로 정리된 JSON 호환 맵입니다.
  Stream<List<Map<String, dynamic>>> watchItems(String teamId, TeamDataKey key);

  /// 항목을 한 번에 씁니다 (공통 메타 `createdBy`·`updatedBy`·타임스탬프는 여기서 채움).
  Future<void> writeItems(
    String teamId,
    TeamDataKey key,
    List<TeamItemWrite> writes, {
    required String uid,
  });

  Future<void> deleteItem(String teamId, TeamDataKey key, String id);

  /// 팀 문서 `teams/{teamId}`를 실시간으로 구독합니다 (없으면 `null`).
  ///
  /// 값은 [normalizeRemoteItem]처럼 타임스탬프를 뺀 JSON 호환 맵입니다.
  Stream<Map<String, dynamic>?> watchTeam(String teamId);

  /// 내 멤버 문서 `teams/{teamId}/members/{uid}`를 실시간으로 구독합니다 (없으면 `null`).
  Stream<Map<String, dynamic>?> watchMember(String teamId, String uid);
}

/// Firestore 문서를 로컬 캐시에 저장 가능한 항목 맵으로 바꿉니다.
///
/// - `id`는 문서 ID를 기준으로 맞춥니다.
/// - `createdAt`·`updatedAt` 같은 [Timestamp] 값은 JSON으로 저장할 수 없어 제외합니다.
Map<String, dynamic> normalizeRemoteItem(
  String docId,
  Map<String, dynamic> data,
) {
  final out = <String, dynamic>{};
  data.forEach((field, value) {
    if (value is Timestamp) return;
    out[field] = value;
  });
  out['id'] = docId;
  return out;
}

/// 실제 Firebase Firestore(`teambasket-3e077`, 컬렉션 `teams`) 구현체.
///
/// 옛 ICF 프로젝트의 `icf-data`는 새 프로젝트에 없습니다 (`AGENTS.md` 3.1).
class FirestoreTeamDataSource implements TeamRemoteDataSource {
  FirestoreTeamDataSource({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  static const String teamsCollection = 'teams';

  /// 배치 한 번에 담는 최대 쓰기 수 (Firestore 한도 500보다 여유 있게).
  static const int _batchLimit = 400;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _items(
    String teamId,
    TeamDataKey key,
  ) {
    return _firestore
        .collection(teamsCollection)
        .doc(teamId)
        .collection(key.collection);
  }

  @override
  String newDocumentId() => _firestore.collection(teamsCollection).doc().id;

  @override
  Stream<List<Map<String, dynamic>>> watchItems(
    String teamId,
    TeamDataKey key,
  ) {
    return _items(teamId, key).snapshots().map(
      (query) => query.docs
          .map((doc) => normalizeRemoteItem(doc.id, doc.data()))
          .toList(growable: false),
    );
  }

  @override
  Future<void> writeItems(
    String teamId,
    TeamDataKey key,
    List<TeamItemWrite> writes, {
    required String uid,
  }) async {
    final collection = _items(teamId, key);
    for (var start = 0; start < writes.length; start += _batchLimit) {
      final batch = _firestore.batch();
      final end = (start + _batchLimit).clamp(0, writes.length);
      for (final write in writes.sublist(start, end)) {
        final ref = collection.doc(write.id);
        if (write.isNew) {
          batch.set(ref, <String, dynamic>{
            ...write.data,
            'id': write.id,
            'sortOrder': write.sortOrder,
            'createdBy': uid,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedBy': uid,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          // merge: 항목 필드만 교체하고 createdBy·createdAt·sortOrder는 보존합니다.
          batch.set(ref, <String, dynamic>{
            ...write.data,
            'id': write.id,
            'updatedBy': uid,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      }
      await batch.commit();
    }
  }

  @override
  Future<void> deleteItem(String teamId, TeamDataKey key, String id) {
    return _items(teamId, key).doc(id).delete();
  }

  @override
  Stream<Map<String, dynamic>?> watchTeam(String teamId) {
    return _watchDoc(_firestore.collection(teamsCollection).doc(teamId));
  }

  @override
  Stream<Map<String, dynamic>?> watchMember(String teamId, String uid) {
    return _watchDoc(
      _firestore
          .collection(teamsCollection)
          .doc(teamId)
          .collection('members')
          .doc(uid),
    );
  }

  Stream<Map<String, dynamic>?> _watchDoc(
    DocumentReference<Map<String, dynamic>> ref,
  ) {
    return ref
        .snapshots()
        // 오프라인 캐시에 아직 없는 문서를 "없음"으로 오인하면 캐시에서 복원한 역할이
        // 지워지므로, 캐시에서 온 '문서 없음' 결과는 건너뛰고 서버 응답을 기다립니다.
        .where((doc) => !(doc.metadata.isFromCache && !doc.exists))
        .map((doc) {
          final data = doc.data();
          if (!doc.exists || data == null) return null;
          return normalizeRemoteItem(doc.id, data);
        });
  }
}
