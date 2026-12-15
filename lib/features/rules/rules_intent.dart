import 'package:team_basket/domain/domain.dart';

/// 경기 규칙 탭 사용자 액션 및 시스템 입력 Intent (`sealed class`).
sealed class RulesIntent {
  const RulesIntent();
}

final class RulesStarted extends RulesIntent {
  const RulesStarted();
}

final class RulesSnapshotUpdated extends RulesIntent {
  const RulesSnapshotUpdated(this.snapshot);

  final TeamSnapshot snapshot;
}

final class RulesAddRequested extends RulesIntent {
  const RulesAddRequested({required this.title, required this.desc});

  final String title;
  final String desc;
}

final class RulesDeleteRequested extends RulesIntent {
  const RulesDeleteRequested(this.rule);

  final RuleItem rule;
}

final class RulesDeleteConfirmed extends RulesIntent {
  const RulesDeleteConfirmed(this.ruleId);

  final String ruleId;
}
