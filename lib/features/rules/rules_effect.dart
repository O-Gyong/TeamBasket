import 'package:team_basket/domain/domain.dart';

/// 경기 규칙 탭 일회성 사이드 이펙트 (`sealed class`).
sealed class RulesEffect {
  const RulesEffect();
}

final class RulesConfirmDeleteEffect extends RulesEffect {
  const RulesConfirmDeleteEffect(this.rule);

  final RuleItem rule;
}

final class RulesClearInputEffect extends RulesEffect {
  const RulesClearInputEffect();
}

final class RulesShowMessageEffect extends RulesEffect {
  const RulesShowMessageEffect(this.message, {this.isError = false});

  final String message;
  final bool isError;
}
