import 'package:team_basket/core/layout/nav_tab.dart';
import 'package:team_basket/domain/entities/team_snapshot.dart';

/// 대시보드 사용자 액션 및 시스템 입력 Intent (`sealed class`).
sealed class DashboardIntent {
  const DashboardIntent();
}

/// 대시보드 진입 및 실시간 데이터 스트림 구독 시작.
final class DashboardStarted extends DashboardIntent {
  const DashboardStarted();
}

/// Repository로부터 새 도메인 스냅샷이 수신됨.
final class DashboardSnapshotUpdated extends DashboardIntent {
  const DashboardSnapshotUpdated(this.snapshot);

  final TeamSnapshot snapshot;
}

/// 다른 탭으로 이동 요청 (히어로 버튼, 통계 카드, 전체보기).
final class DashboardOpenTabRequested extends DashboardIntent {
  const DashboardOpenTabRequested(this.tab);

  final IcfTab tab;
}

/// 최근 등록된 전술 카드를 눌러 전술보드에서 바로 열기 요청.
final class DashboardOpenTacticRequested extends DashboardIntent {
  const DashboardOpenTacticRequested(this.tacticId);

  final String tacticId;
}
