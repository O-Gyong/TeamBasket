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

  /// 같은 이름의 팀이 이미 있는지 확인합니다 (Cloud Function `checkTeamName`).
  /// 이름 중복은 허용하므로 안내용으로만 씁니다.
  Future<bool> isTeamNameTaken(String name);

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

  // ---------------------------------------------------------------------------
  // 팀 관리 (#19, 설계 문서 7.4 ~ 7.8)
  // ---------------------------------------------------------------------------

  /// [teamId] 팀의 멤버 목록 (팀장 → 운영진 → 팀원 순).
  Stream<List<TeamMember>> watchMembers(String teamId);

  /// [teamId] 팀의 대기 중인 가입 요청 (요청 순). 팀장·운영진만 읽을 수 있습니다.
  Stream<List<JoinRequest>> watchPendingJoinRequests(String teamId);

  /// 가입 요청을 수락합니다: 요청 삭제, 팀원으로 등록, 멤버 수 1 증가 (한 트랜잭션).
  /// 요청 문서가 지워지므로 결정자 기록(`decidedBy`)은 거절 때만 남습니다.
  Future<void> acceptJoinRequest({required JoinRequest request});

  /// 가입 요청을 거절합니다 (요청자에게 거절 안내가 보입니다).
  Future<void> rejectJoinRequest({
    required JoinRequest request,
    required String decidedBy,
  });

  /// 초대 코드를 새로 발급하고 이전 코드를 없앱니다. 새 코드를 반환합니다.
  Future<String> regenerateInviteCode(String teamId);

  /// 팀 이름을 바꾸고 초대 코드의 팀 이름 사본도 함께 바꿉니다.
  Future<void> renameTeam({required String teamId, required String name});

  /// 멤버를 팀에서 뺍니다 (내보내기·나가기). 팀장은 뺄 수 없습니다.
  Future<void> removeMember({required String teamId, required String uid});

  /// 팀장을 [toUid]에게 넘기고 [fromUid]는 팀원이 됩니다.
  Future<void> transferOwnership({
    required String teamId,
    required String fromUid,
    required String toUid,
  });

  /// 팀과 팀의 모든 데이터·파일을 삭제합니다 (Cloud Function `deleteTeam`, 팀장 전용).
  Future<void> deleteTeam(String teamId);
}

/// 팀 작업 실패 (권한 없음, 네트워크 오류 등). [message]는 화면에 그대로 보여 줍니다.
final class TeamException implements Exception {
  const TeamException(this.message);

  final String message;

  @override
  String toString() => 'TeamException($message)';
}
