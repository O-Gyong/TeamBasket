import 'package:team_basket/domain/entities/entities.dart';

/// 현재 팀(`teams/{teamId}`)의 데이터 6종에 대한 도메인 Repository 추상 인터페이스.
///
/// Presentation(`features/*`)은 오직 이 인터페이스에만 의존하며
/// Firestore / LocalCache 등 구체적인 Data 구현을 알지 못합니다.
///
/// 저장은 **항목 단위**입니다 (`docs/team-data-design.md` 5장). 목록 전체를 덮어쓰지 않으므로
/// 여러 멤버가 동시에 편집해도 서로의 변경을 지우지 않습니다.
abstract interface class TeamDataRepository {
  TeamSnapshot get currentSnapshot;

  Stream<TeamSnapshot> watchSnapshot();

  /// 현재 열린 팀 ID. `null`이면 로컬 모드(원격 동기화 없음)입니다.
  String? get currentTeamId;

  /// 마지막으로 연 팀의 로컬 캐시를 먼저 표시합니다 (오프라인 우선 시작).
  ///
  /// 원격 동기화는 시작하지 않으며, 복원한 팀 ID를 반환합니다 (없으면 `null`).
  Future<String?> restoreLastTeam();

  /// [teamId] 팀을 열고 [uid] 사용자로 실시간 동기화를 시작합니다.
  ///
  /// 이미 같은 팀·사용자로 열려 있으면 아무것도 하지 않습니다.
  Future<void> openTeam({required String teamId, required String uid});

  /// 열린 팀의 동기화를 멈추고 로컬 모드로 돌아갑니다.
  ///
  /// [clearCache]가 `true`면 그 팀의 로컬 캐시와 마지막 팀 기록도 지웁니다 (로그아웃·탈퇴).
  Future<void> closeTeam({bool clearCache = false});

  /// 새 항목에 쓸 고유 ID (Firestore 자동 ID 형식).
  String newItemId();

  /// 항목 하나를 추가하거나 수정합니다.
  Future<void> upsertItem(TeamDataItem item);

  /// 여러 항목을 한 번에 추가하거나 수정합니다 (예: 지난 경기 자동 종료).
  Future<void> upsertItems(List<TeamDataItem> items);

  /// [key] 종류에서 [id] 항목을 삭제합니다.
  Future<void> deleteItem(TeamDataKey key, String id);

  /// 새 팀의 기본 데이터(스킬·규칙·라인업)를 시드합니다.
  ///
  /// 이미 있는 항목은 건드리지 않아 여러 번 호출해도 안전합니다.
  Future<void> seedDefaultData();

  Future<void> dispose();
}
