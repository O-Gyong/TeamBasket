/// 열 팀을 정하는 설정 (#18 온보딩 전까지 개발용).
///
/// 빌드 시 주입: `--dart-define=DEV_TEAM_ID=<teamId>` 또는 `config/auth.json`의 `DEV_TEAM_ID`.
/// #18 온보딩(팀 생성·초대 코드 참여)이 들어오면 `users/{uid}.currentTeamId`로 대체합니다.
abstract final class TeamConfig {
  /// 로그인 후 열 개발용 팀 ID. 비어 있으면 마지막으로 연 팀을 엽니다.
  static const String devTeamId = String.fromEnvironment('DEV_TEAM_ID');
}
