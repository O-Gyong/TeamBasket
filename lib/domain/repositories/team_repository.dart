import 'package:team_basket/domain/entities/entities.dart';

/// 팀 소속·온보딩 도메인 Repository (`users`, `teams`, `members`, `joinRequests`, `inviteCodes`).
///
/// 팀 데이터 6종은 [TeamDataRepository]가 맡습니다.
/// 구현체는 실패를 [TeamException]으로 바꿔 던집니다.
abstract interface class TeamRepository {
  /// `users/{uid}` 문서를 읽고, 없으면 만듭니다 (첫 로그인).
  Future<UserProfile> ensureUserProfile(AuthUser user);

  /// 현재 버전 약관 동의를 기록합니다.
  Future<void> acceptTerms({required String uid, required String version});

  /// 마지막으로 사용한 팀을 기록합니다 (`users.currentTeamId`).
  Future<void> setCurrentTeam({required String uid, required String teamId});

  /// 내가 속한 팀의 멤버 문서들 (컬렉션 그룹 쿼리).
  Stream<List<TeamMember>> watchMyMemberships(String uid);

  /// 내가 보낸 가입 요청들 (컬렉션 그룹 쿼리).
  Stream<List<JoinRequest>> watchMyJoinRequests(String uid);

  /// 팀을 만들고 나를 팀장으로 등록합니다. 초대 코드도 함께 발급합니다.
  Future<Team> createTeam({required AuthUser owner, required String name});

  /// 초대 코드로 팀을 찾습니다. 없으면 `null`.
  Future<InviteCodeInfo?> lookupInviteCode(String code);

  /// 가입을 요청합니다. 거절된 요청이 있으면 대기 상태로 다시 보냅니다.
  Future<void> requestToJoin({
    required AuthUser user,
    required InviteCodeInfo invite,
  });

  /// 내 가입 요청을 삭제합니다 (요청 취소, 거절 확인).
  Future<void> deleteJoinRequest({required String uid, required String teamId});
}

/// 팀 작업 실패 (권한 없음, 네트워크 오류 등). [message]는 화면에 그대로 보여 줍니다.
final class TeamException implements Exception {
  const TeamException(this.message);

  final String message;

  @override
  String toString() => 'TeamException($message)';
}
