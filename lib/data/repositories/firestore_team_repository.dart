import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:team_basket/domain/domain.dart';

/// [TeamRepository]의 Firestore 구현 (`docs/team-data-design.md` 4.1~4.5, 7.1~7.3).
///
/// 레거시 `icf-data` 컬렉션은 읽거나 쓰지 않습니다 (`AGENTS.md` 3.1).
class FirestoreTeamRepository implements TeamRepository {
  FirestoreTeamRepository({
    FirebaseFirestore? firestore,
    String Function()? inviteCodeGenerator,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _generateInviteCode = inviteCodeGenerator ?? InviteCodes.generate;

  static const String usersCollection = 'users';
  static const String teamsCollection = 'teams';
  static const String membersCollection = 'members';
  static const String joinRequestsCollection = 'joinRequests';
  static const String inviteCodesCollection = 'inviteCodes';

  /// 초대 코드가 이미 있을 때 새로 만들어 보는 최대 횟수.
  static const int _maxInviteCodeAttempts = 5;

  final FirebaseFirestore _firestore;
  final String Function() _generateInviteCode;

  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _firestore.collection(usersCollection).doc(uid);

  DocumentReference<Map<String, dynamic>> _team(String teamId) =>
      _firestore.collection(teamsCollection).doc(teamId);

  DocumentReference<Map<String, dynamic>> _joinRequest(
    String teamId,
    String uid,
  ) => _team(teamId).collection(joinRequestsCollection).doc(uid);

  DocumentReference<Map<String, dynamic>> _inviteCode(String code) =>
      _firestore.collection(inviteCodesCollection).doc(code);

  @override
  Future<UserProfile> ensureUserProfile(AuthUser user) {
    return _guard('사용자 정보를 불러오지 못했습니다', () async {
      final ref = _user(user.uid);
      final snapshot = await ref.get();
      final data = snapshot.data();
      if (snapshot.exists && data != null) {
        return userProfileFromFirestore(user.uid, data);
      }
      await ref.set(<String, dynamic>{
        'displayName': user.displayName,
        'photoUrl': user.photoUrl,
        'provider': user.provider?.id,
        'termsAcceptedAt': null,
        'termsVersion': null,
        'currentTeamId': null,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return UserProfile(
        uid: user.uid,
        displayName: user.displayName,
        photoUrl: user.photoUrl,
      );
    });
  }

  @override
  Future<void> acceptTerms({required String uid, required String version}) {
    return _guard('약관 동의를 저장하지 못했습니다', () {
      return _user(uid).set(<String, dynamic>{
        'termsAcceptedAt': FieldValue.serverTimestamp(),
        'termsVersion': version,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  @override
  Future<void> setCurrentTeam({required String uid, required String teamId}) {
    return _guard('마지막 사용 팀을 저장하지 못했습니다', () {
      return _user(uid).set(<String, dynamic>{
        'currentTeamId': teamId,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  @override
  Stream<List<TeamMember>> watchMyMemberships(String uid) {
    // 컬렉션 그룹 쿼리는 반드시 uid 필드 필터를 포함해야 보안 규칙을 통과합니다 (10장).
    return _watchGroup(
      _firestore
          .collectionGroup(membersCollection)
          .where('uid', isEqualTo: uid),
      teamMemberFromFirestore,
      '소속 팀을 불러오지 못했습니다',
    );
  }

  @override
  Stream<List<JoinRequest>> watchMyJoinRequests(String uid) {
    return _watchGroup(
      _firestore
          .collectionGroup(joinRequestsCollection)
          .where('uid', isEqualTo: uid),
      joinRequestFromFirestore,
      '가입 요청을 불러오지 못했습니다',
    );
  }

  Stream<List<T>> _watchGroup<T>(
    Query<Map<String, dynamic>> query,
    T Function(Map<String, dynamic> data) parse,
    String failure,
  ) {
    return query
        .snapshots()
        // 처음 보는 쿼리의 빈 오프라인 캐시 결과는 "소속 팀 없음"으로 오인하지 않도록 건너뜁니다.
        .where((s) => !(s.metadata.isFromCache && s.docs.isEmpty))
        .map((s) => s.docs.map((d) => parse(d.data())).toList(growable: false))
        .transform(
          StreamTransformer.fromHandlers(
            handleError: (error, stackTrace, sink) =>
                sink.addError(toTeamException(error, failure), stackTrace),
          ),
        );
  }

  @override
  Future<Team> createTeam({required AuthUser owner, required String name}) {
    return _guard('팀을 만들지 못했습니다', () async {
      final teamName = name.trim();
      final teamRef = _firestore.collection(teamsCollection).doc();
      final code = await _reserveFreeInviteCode();

      // 팀·팀장 멤버·초대 코드·마지막 사용 팀을 한 배치로 씁니다 (7.2).
      // 기본 데이터 시드는 이 배치가 커밋된 뒤 별도로 합니다 (규칙의 isMember 평가 때문).
      final batch = _firestore.batch()
        ..set(teamRef, <String, dynamic>{
          'name': teamName,
          'ownerUid': owner.uid,
          'inviteCode': code,
          'logoUrl': null,
          'memberCount': 1,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        })
        ..set(teamRef.collection(membersCollection).doc(owner.uid), {
          'uid': owner.uid,
          'teamId': teamRef.id,
          'role': TeamRole.owner.id,
          'displayName': owner.displayName,
          'photoUrl': owner.photoUrl,
          'playerId': null,
          'joinedAt': FieldValue.serverTimestamp(),
        })
        ..set(_inviteCode(code), <String, dynamic>{
          'teamId': teamRef.id,
          'teamName': teamName,
          'createdAt': FieldValue.serverTimestamp(),
        })
        ..set(_user(owner.uid), <String, dynamic>{
          'currentTeamId': teamRef.id,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      await batch.commit();

      return Team(
        id: teamRef.id,
        name: teamName,
        ownerUid: owner.uid,
        inviteCode: code,
      );
    });
  }

  /// 아직 쓰이지 않은 초대 코드를 고릅니다.
  Future<String> _reserveFreeInviteCode() async {
    for (var attempt = 0; attempt < _maxInviteCodeAttempts; attempt++) {
      final code = _generateInviteCode();
      final existing = await _inviteCode(code).get();
      if (!existing.exists) return code;
    }
    throw const TeamException('초대 코드를 만들지 못했습니다. 잠시 후 다시 시도하세요.');
  }

  @override
  Future<InviteCodeInfo?> lookupInviteCode(String code) {
    return _guard('초대 코드를 확인하지 못했습니다', () async {
      final snapshot = await _inviteCode(code).get();
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return null;
      final teamId = data['teamId'];
      if (teamId is! String || teamId.isEmpty) return null;
      return InviteCodeInfo(
        code: code,
        teamId: teamId,
        teamName: (data['teamName'] as String?) ?? '',
      );
    });
  }

  @override
  Future<void> requestToJoin({
    required AuthUser user,
    required InviteCodeInfo invite,
  }) {
    return _guard('가입 요청을 보내지 못했습니다', () {
      // 거절된 요청이 있으면 덮어써 대기 상태로 되돌립니다 (규칙상 update로 평가, 4.4).
      return _joinRequest(invite.teamId, user.uid).set(<String, dynamic>{
        'uid': user.uid,
        'teamId': invite.teamId,
        'teamName': invite.teamName,
        'displayName': user.displayName,
        'photoUrl': user.photoUrl,
        'status': JoinRequestStatus.pending.id,
        'message': null,
        'requestedAt': FieldValue.serverTimestamp(),
        'decidedAt': null,
        'decidedBy': null,
      });
    });
  }

  @override
  Future<void> deleteJoinRequest({
    required String uid,
    required String teamId,
  }) {
    return _guard('가입 요청을 삭제하지 못했습니다', () {
      return _joinRequest(teamId, uid).delete();
    });
  }

  Future<T> _guard<T>(String failure, Future<T> Function() action) async {
    try {
      return await action();
    } on TeamException {
      rethrow;
    } catch (e) {
      throw toTeamException(e, failure);
    }
  }
}

/// Firestore 오류를 화면에 보여 줄 [TeamException]으로 바꿉니다.
TeamException toTeamException(Object error, String failure) {
  if (error is TeamException) return error;
  if (error is FirebaseException) {
    final reason = switch (error.code) {
      'permission-denied' => '권한이 없습니다',
      'unavailable' => '네트워크에 연결할 수 없습니다',
      'failed-precondition' => '서버 설정(색인)이 필요합니다',
      _ => error.message ?? error.code,
    };
    return TeamException('$failure ($reason).');
  }
  return TeamException('$failure ($error).');
}

DateTime? _dateOf(Object? value) => value is Timestamp ? value.toDate() : null;

String? _stringOf(Object? value) => value is String ? value : null;

UserProfile userProfileFromFirestore(String uid, Map<String, dynamic> data) {
  return UserProfile(
    uid: uid,
    displayName: _stringOf(data['displayName']),
    photoUrl: _stringOf(data['photoUrl']),
    termsAcceptedAt: _dateOf(data['termsAcceptedAt']),
    termsVersion: _stringOf(data['termsVersion']),
    currentTeamId: _stringOf(data['currentTeamId']),
  );
}

TeamMember teamMemberFromFirestore(Map<String, dynamic> data) {
  return TeamMember(
    uid: _stringOf(data['uid']) ?? '',
    teamId: _stringOf(data['teamId']) ?? '',
    role: TeamRole.fromId(data['role']),
    displayName: _stringOf(data['displayName']),
    photoUrl: _stringOf(data['photoUrl']),
    playerId: _stringOf(data['playerId']),
    joinedAt: _dateOf(data['joinedAt']),
  );
}

JoinRequest joinRequestFromFirestore(Map<String, dynamic> data) {
  return JoinRequest(
    uid: _stringOf(data['uid']) ?? '',
    teamId: _stringOf(data['teamId']) ?? '',
    teamName: _stringOf(data['teamName']) ?? '',
    status: JoinRequestStatus.fromId(data['status']),
    displayName: _stringOf(data['displayName']),
    photoUrl: _stringOf(data['photoUrl']),
    requestedAt: _dateOf(data['requestedAt']),
  );
}
