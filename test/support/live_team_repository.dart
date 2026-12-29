import 'dart:async';

import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';

/// 테스트용 [TeamRepository]: [FirestoreTeamRepository]에 위임하되,
/// 가짜 Firestore가 컬렉션 그룹 쿼리 변경을 다시 보내 주지 않는 한계를 보완합니다.
///
/// 이 Repository로 쓴 뒤에는 자동으로, 테스트가 DB를 직접 바꾼 뒤에는 [refresh]로
/// 내 소속 팀·가입 요청 스트림에 최신 결과를 흘려 보냅니다 (실제 Firestore의 실시간 동작을 흉내).
class LiveTeamRepository implements TeamRepository {
  LiveTeamRepository(this.inner);

  final FirestoreTeamRepository inner;
  final _members = <String, StreamController<List<TeamMember>>>{};
  final _requests = <String, StreamController<List<JoinRequest>>>{};

  /// 구독 중인 스트림에 현재 DB 결과를 다시 보냅니다.
  Future<void> refresh() async {
    for (final MapEntry(key: uid, value: c) in _members.entries) {
      if (c.hasListener) c.add(await inner.watchMyMemberships(uid).first);
    }
    for (final MapEntry(key: uid, value: c) in _requests.entries) {
      if (c.hasListener) c.add(await inner.watchMyJoinRequests(uid).first);
    }
  }

  Future<T> _thenRefresh<T>(Future<T> action) async {
    final result = await action;
    await refresh();
    return result;
  }

  @override
  Stream<List<TeamMember>> watchMyMemberships(String uid) {
    late final StreamController<List<TeamMember>> controller;
    controller = _members[uid] ??= StreamController.broadcast(
      onListen: () async =>
          controller.add(await inner.watchMyMemberships(uid).first),
    );
    return controller.stream;
  }

  @override
  Stream<List<JoinRequest>> watchMyJoinRequests(String uid) {
    late final StreamController<List<JoinRequest>> controller;
    controller = _requests[uid] ??= StreamController.broadcast(
      onListen: () async =>
          controller.add(await inner.watchMyJoinRequests(uid).first),
    );
    return controller.stream;
  }

  @override
  Future<UserProfile> ensureUserProfile(AuthUser user) =>
      inner.ensureUserProfile(user);

  @override
  Future<void> acceptTerms({required String uid, required String version}) =>
      inner.acceptTerms(uid: uid, version: version);

  @override
  Future<void> setCurrentTeam({required String uid, required String teamId}) =>
      inner.setCurrentTeam(uid: uid, teamId: teamId);

  @override
  Future<Team> createTeam({required AuthUser owner, required String name}) =>
      _thenRefresh(inner.createTeam(owner: owner, name: name));

  @override
  Future<InviteCodeInfo?> lookupInviteCode(String code) =>
      inner.lookupInviteCode(code);

  @override
  Future<void> requestToJoin({
    required AuthUser user,
    required InviteCodeInfo invite,
  }) => _thenRefresh(inner.requestToJoin(user: user, invite: invite));

  @override
  Future<void> deleteJoinRequest({
    required String uid,
    required String teamId,
  }) => _thenRefresh(inner.deleteJoinRequest(uid: uid, teamId: teamId));
  @override
  Stream<List<TeamMember>> watchMembers(String teamId) =>
      inner.watchMembers(teamId);

  @override
  Stream<List<JoinRequest>> watchPendingJoinRequests(String teamId) =>
      inner.watchPendingJoinRequests(teamId);

  @override
  Future<void> acceptJoinRequest({required JoinRequest request}) =>
      _thenRefresh(inner.acceptJoinRequest(request: request));

  @override
  Future<void> rejectJoinRequest({
    required JoinRequest request,
    required String decidedBy,
  }) => _thenRefresh(
    inner.rejectJoinRequest(request: request, decidedBy: decidedBy),
  );

  @override
  Future<String> regenerateInviteCode(String teamId) =>
      inner.regenerateInviteCode(teamId);

  @override
  Future<void> renameTeam({required String teamId, required String name}) =>
      inner.renameTeam(teamId: teamId, name: name);

  @override
  Future<void> removeMember({required String teamId, required String uid}) =>
      _thenRefresh(inner.removeMember(teamId: teamId, uid: uid));

  @override
  Future<void> transferOwnership({
    required String teamId,
    required String fromUid,
    required String toUid,
  }) => _thenRefresh(
    inner.transferOwnership(teamId: teamId, fromUid: fromUid, toUid: toUid),
  );

  @override
  Future<bool> isTeamNameTaken(String name) => inner.isTeamNameTaken(name);

  @override
  Future<void> deleteTeam(String teamId) =>
      _thenRefresh(inner.deleteTeam(teamId));
}
