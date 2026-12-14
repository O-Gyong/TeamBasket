import 'package:team_basket/core/layout/nav_tab.dart';

/// '더보기' 탭 일회성 사이드 이펙트.
sealed class MoreEffect {
  const MoreEffect();
}

/// 선택한 하위 탭(스킬 / 경기 규칙)으로 이동.
final class MoreNavigateToTabEffect extends MoreEffect {
  const MoreNavigateToTabEffect(this.tab);

  final IcfTab tab;
}
