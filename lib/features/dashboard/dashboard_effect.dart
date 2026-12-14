import 'package:team_basket/core/layout/nav_tab.dart';

/// 대시보드 일회성 사이드 이펙트 (`sealed class`).
sealed class DashboardEffect {
  const DashboardEffect();
}

final class DashboardNavigateToTabEffect extends DashboardEffect {
  const DashboardNavigateToTabEffect(this.tab);

  final IcfTab tab;
}

final class DashboardNavigateToTacticEffect extends DashboardEffect {
  const DashboardNavigateToTacticEffect(this.tacticId);

  final String tacticId;
}
