import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:team_basket/domain/entities/entities.dart';

/// Firestore `icf-data` 원격 데이터소스 추상 인터페이스.
abstract interface class IcfRemoteDataSource {
  Future<List<Map<String, dynamic>>?> getDocumentItems(IcfDataKey key);

  Future<void> setDocumentItems(
    IcfDataKey key,
    List<Map<String, dynamic>> items,
  );

  Stream<List<Map<String, dynamic>>?> watchDocumentItems(IcfDataKey key);
}

/// 실제 Firebase Firestore(`icf-inchangfriend`, 컬렉션 `icf-data`) 구현체.
class FirestoreRemoteDataSource implements IcfRemoteDataSource {
  FirestoreRemoteDataSource({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  static const String collectionName = 'icf-data';

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _docRef(IcfDataKey key) {
    return _firestore.collection(collectionName).doc(key.docId);
  }

  List<Map<String, dynamic>>? _extractItems(
    DocumentSnapshot<Map<String, dynamic>> snap,
  ) {
    if (!snap.exists) return null;
    final data = snap.data();
    final raw = data?['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  @override
  Future<List<Map<String, dynamic>>?> getDocumentItems(IcfDataKey key) async {
    final snap = await _docRef(key).get();
    return _extractItems(snap);
  }

  @override
  Future<void> setDocumentItems(
    IcfDataKey key,
    List<Map<String, dynamic>> items,
  ) async {
    final sanitized = sanitizeItemsForFirestore(items);
    await _docRef(key).set(<String, dynamic>{'items': sanitized});
  }

  @override
  Stream<List<Map<String, dynamic>>?> watchDocumentItems(IcfDataKey key) {
    return _docRef(key).snapshots().map(_extractItems);
  }
}
