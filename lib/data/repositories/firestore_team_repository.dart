import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:team_basket/data/config/auth_config.dart';
import 'package:team_basket/domain/domain.dart';

/// 팀 삭제 Cloud Function 호출 (테스트에서 바꿔 끼우기 위한 형태).
typedef DeleteTeamCall = Future<void> Function(String teamId);

/// 팀 이름 중복 확인 Cloud Function 호출. 같은 이름의 팀이 있으면 `true`.
typedef CheckTeamNameCall = Future<bool> Function(String name);

/// [TeamRepository]의 Firestore 구현 (`docs/team-data-design.md` 4.1~4.5, 7.1~7.8).
///
/// 옛 ICF 프로젝트의 `icf-data`는 새 프로젝트에 없습니다 (`AGENTS.md` 3.1).
class FirestoreTeamRepository implements TeamRepository {
  FirestoreTeamRepository({
    FirebaseFirestore? firestore,
    String Function()? inviteCodeGenerator,
    DeleteTeamCall? deleteTeamCall,
    CheckTeamNameCall? checkTeamNameCall,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _generateInviteCode = inviteCodeGenerator ?? InviteCodes.generate,
       _deleteTeamCall = deleteTeamCall ?? _callDeleteTeamFunction,
       _checkTeamNameCall = checkTeamNameCall ?? _callCheckTeamNameFunction;

  /// 팀 삭제 Cloud Function 이름 (`functions/src/index.ts`).
  static const String deleteTeamFunction = 'deleteTeam';

  /// 팀 이름 중복 확인 Cloud Function 이름.
  static const String checkTeamNameFunction = 'checkTeamName';

  static const String usersCollection = 'users';
  static const String teamsCollection = 'teams';
  static const String membersCollection = 'members';
  static const String joinRequestsCollection = 'joinRequests';
  static const String inviteCodesCollection = 'inviteCodes';

  /// 초대 코드가 이미 있을 때 새로 만들어 보는 최대 횟수.
  static const int _maxInviteCodeAttempts = 5;

  final FirebaseFirestore _firestore;
  final String Function() _generateInviteCode;
  final DeleteTeamCall _deleteTeamCall;
  final CheckTeamNameCall _checkTeamNameCall;

  static Future<void> _callDeleteTeamFunction(String teamId) async {
    await FirebaseFunctions.instanceFor(
      region: AuthConfig.defaultFunctionsRegion,
    ).httpsCallable(deleteTeamFunction).call<Object?>({'teamId': teamId});
  }

  static Future<bool> _callCheckTeamNameFunction(String name) async {
    final result = await FirebaseFunctions.instanceFor(
      region: AuthConfig.defaultFunctionsRegion,
    ).httpsCallable(checkTeamNameFunction).call<Object?>({'name': name});
    final data = result.data;
    return data is Map && data['taken'] == true;
  }

  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _firestore.collection(usersCollection).doc(uid);

  DocumentReference<Map<String, dynamic>> _team(String teamId) =>
      _firestore.collection(teamsCollection).doc(teamId);

  DocumentReference<Map<String, dynamic>> _member(String teamId, String uid) =>
      _team(teamId).collection(membersCollection).doc(uid);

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
    // 결과가 전과 같으면 서버 확인은 메타데이터(`isFromCache`)만 바뀐 이벤트로 옵니다.
    // 이것까지 받아야 다시 켠 앱이 "가입 요청 없음" 같은 빈 결과를 확정할 수 있습니다.
    return query
        .snapshots(includeMetadataChanges: true)
        // 처음 보는 쿼리의 빈 오프라인 캐시 결과는 "소속 팀 없음"으로 오인하지 않도록 건너뜁니다.
        .where((s) => !(s.metadata.isFromCache && s.docs.isEmpty))
        .map((s) => s.docs.map((d) => parse(d.data())).toList(growable: false))
        .distinct(listEquals)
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
          'nameKey': TeamNames.keyOf(teamName),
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

  // ---------------------------------------------------------------------------
  // 팀 관리 (#19)
  // ---------------------------------------------------------------------------

  @override
  Stream<List<TeamMember>> watchMembers(String teamId) {
    return _team(teamId)
        .collection(membersCollection)
        .snapshots()
        .map(
          (s) => sortTeamMembers(
            s.docs.map((d) => teamMemberFromFirestore(d.data())),
          ),
        )
        .transform(_errorsAsTeamException('멤버 목록을 불러오지 못했습니다'));
  }

  @override
  Stream<List<JoinRequest>> watchPendingJoinRequests(String teamId) {
    return _team(teamId)
        .collection(joinRequestsCollection)
        .where('status', isEqualTo: JoinRequestStatus.pending.id)
        .snapshots()
        .map((s) {
          final list = s.docs
              .map((d) => joinRequestFromFirestore(d.data()))
              .toList();
          // 서버 시각이 아직 없는(방금 보낸) 요청은 맨 뒤로.
          list.sort((a, b) {
            final ar = a.requestedAt, br = b.requestedAt;
            if (ar == null && br == null) return 0;
            if (ar == null) return 1;
            if (br == null) return -1;
            return ar.compareTo(br);
          });
          return List<JoinRequest>.unmodifiable(list);
        })
        .transform(_errorsAsTeamException('가입 요청을 불러오지 못했습니다'));
  }

  StreamTransformer<T, T> _errorsAsTeamException<T>(String failure) {
    return StreamTransformer<T, T>.fromHandlers(
      handleError: (error, stackTrace, sink) =>
          sink.addError(toTeamException(error, failure), stackTrace),
    );
  }

  @override
  Future<void> acceptJoinRequest({required JoinRequest request}) {
    return _guard('가입 요청을 수락하지 못했습니다', () {
      final requestRef = _joinRequest(request.teamId, request.uid);
      final memberRef = _member(request.teamId, request.uid);
      final teamRef = _team(request.teamId);
      // 요청 삭제, 멤버 생성, 멤버 수 증가를 한 트랜잭션으로 (7.4).
      return _firestore.runTransaction((tx) async {
        final current = await tx.get(requestRef);
        final data = current.data();
        if (!current.exists || data == null) {
          throw const TeamException('이미 처리되었거나 취소된 가입 요청입니다.');
        }
        final pending = joinRequestFromFirestore(data);
        if (!pending.isPending) {
          throw const TeamException('이미 거절한 가입 요청입니다.');
        }
        final existing = await tx.get(memberRef);
        tx.delete(requestRef);
        if (existing.exists) return; // 이미 멤버면 요청만 정리
        tx
          ..set(memberRef, <String, dynamic>{
            'uid': request.uid,
            'teamId': request.teamId,
            'role': TeamRole.member.id,
            'displayName': pending.displayName,
            'photoUrl': pending.photoUrl,
            'playerId': null,
            'joinedAt': FieldValue.serverTimestamp(),
          })
          ..update(teamRef, <String, dynamic>{
            'memberCount': FieldValue.increment(1),
            'updatedAt': FieldValue.serverTimestamp(),
          });
      });
    });
  }

  @override
  Future<void> rejectJoinRequest({
    required JoinRequest request,
    required String decidedBy,
  }) {
    return _guard('가입 요청을 거절하지 못했습니다', () {
      return _joinRequest(request.teamId, request.uid).update(<String, dynamic>{
        'status': JoinRequestStatus.rejected.id,
        'decidedAt': FieldValue.serverTimestamp(),
        'decidedBy': decidedBy,
      });
    });
  }

  @override
  Future<String> regenerateInviteCode(String teamId) {
    return _guard('초대 코드를 새로 만들지 못했습니다', () async {
      final code = await _reserveFreeInviteCode();
      final teamRef = _team(teamId);
      // 이전 코드 삭제, 새 코드 생성, 팀 문서 갱신을 한 트랜잭션으로 (4.5).
      await _firestore.runTransaction((tx) async {
        final team = await tx.get(teamRef);
        final data = team.data();
        if (!team.exists || data == null) {
          throw const TeamException('팀을 찾을 수 없습니다.');
        }
        final oldCode = _stringOf(data['inviteCode']);
        if (oldCode != null && oldCode.isNotEmpty && oldCode != code) {
          tx.delete(_inviteCode(oldCode));
        }
        tx
          ..set(_inviteCode(code), <String, dynamic>{
            'teamId': teamId,
            'teamName': _stringOf(data['name']) ?? '',
            'createdAt': FieldValue.serverTimestamp(),
          })
          ..update(teamRef, <String, dynamic>{
            'inviteCode': code,
            'updatedAt': FieldValue.serverTimestamp(),
          });
      });
      return code;
    });
  }

  @override
  Future<void> renameTeam({required String teamId, required String name}) {
    return _guard('팀 이름을 바꾸지 못했습니다', () {
      final teamName = name.trim();
      final teamRef = _team(teamId);
      // 팀 이름과 초대 코드의 팀 이름 사본을 함께 바꿉니다 (7.8).
      return _firestore.runTransaction((tx) async {
        final team = await tx.get(teamRef);
        final data = team.data();
        if (!team.exists || data == null) {
          throw const TeamException('팀을 찾을 수 없습니다.');
        }
        tx.update(teamRef, <String, dynamic>{
          'name': teamName,
          'nameKey': TeamNames.keyOf(teamName),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        final code = _stringOf(data['inviteCode']);
        if (code != null && code.isNotEmpty) {
          tx.update(_inviteCode(code), <String, dynamic>{'teamName': teamName});
        }
      });
    });
  }

  @override
  Future<void> removeMember({required String teamId, required String uid}) {
    return _guard('멤버를 팀에서 빼지 못했습니다', () {
      final memberRef = _member(teamId, uid);
      // 멤버 삭제와 멤버 수 감소를 한 트랜잭션으로 (7.5).
      // 본인 나가기는 규칙에서 memberCount·updatedAt만 바뀌는 경우만 허용합니다.
      return _firestore.runTransaction((tx) async {
        final member = await tx.get(memberRef);
        final data = member.data();
        if (!member.exists || data == null) return;
        if (TeamRole.fromId(data['role']) == TeamRole.owner) {
          throw const TeamException('팀장은 팀을 나갈 수 없습니다. 먼저 팀장을 넘기세요.');
        }
        tx
          ..delete(memberRef)
          ..update(_team(teamId), <String, dynamic>{
            'memberCount': FieldValue.increment(-1),
            'updatedAt': FieldValue.serverTimestamp(),
          });
      });
    });
  }

  @override
  Future<void> transferOwnership({
    required String teamId,
    required String fromUid,
    required String toUid,
  }) {
    return _guard('팀장을 넘기지 못했습니다', () {
      final fromRef = _member(teamId, fromUid);
      final toRef = _member(teamId, toUid);
      final teamRef = _team(teamId);
      return _firestore.runTransaction((tx) async {
        final from = await tx.get(fromRef);
        final to = await tx.get(toRef);
        if (TeamRole.fromId(from.data()?['role']) != TeamRole.owner) {
          throw const TeamException('팀장만 팀장을 넘길 수 있습니다.');
        }
        if (!to.exists) {
          throw const TeamException('팀에 없는 멤버입니다.');
        }
        tx
          ..update(fromRef, <String, dynamic>{'role': TeamRole.member.id})
          ..update(toRef, <String, dynamic>{'role': TeamRole.owner.id})
          ..update(teamRef, <String, dynamic>{
            'ownerUid': toUid,
            'updatedAt': FieldValue.serverTimestamp(),
          });
      });
    });
  }

  @override
  Future<bool> isTeamNameTaken(String name) =>
      _guard('팀 이름을 확인하지 못했습니다', () => _checkTeamNameCall(name.trim()));

  @override
  Future<void> deleteTeam(String teamId) async {
    try {
      await _deleteTeamCall(teamId);
    } on FirebaseFunctionsException catch (e) {
      final reason = switch (e.code) {
        'permission-denied' => '팀장만 팀을 삭제할 수 있습니다',
        'not-found' => '팀을 찾을 수 없습니다',
        'unavailable' => '네트워크에 연결할 수 없습니다',
        _ => e.message ?? e.code,
      };
      throw TeamException('팀을 삭제하지 못했습니다 ($reason).');
    } catch (e) {
      throw toTeamException(e, '팀을 삭제하지 못했습니다');
    }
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

Team teamFromFirestore(String teamId, Map<String, dynamic> data) {
  final count = data['memberCount'];
  return Team(
    id: teamId,
    name: _stringOf(data['name']) ?? '',
    ownerUid: _stringOf(data['ownerUid']) ?? '',
    inviteCode: _stringOf(data['inviteCode']) ?? '',
    logoUrl: _stringOf(data['logoUrl']),
    memberCount: count is num ? count.toInt() : 1,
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
