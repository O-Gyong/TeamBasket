import 'package:team_basket/domain/domain.dart';

/// 전술보드 탭 일회성 사이드 이펙트 (`sealed class`).
sealed class TacticsEffect {
  const TacticsEffect();
}

final class TacticsConfirmDeleteEffect extends TacticsEffect {
  const TacticsConfirmDeleteEffect(this.tactic);

  final TacticItem tactic;
}

final class TacticsOpenExternalUrlEffect extends TacticsEffect {
  const TacticsOpenExternalUrlEffect(this.uri);

  final Uri uri;
}

final class TacticsShowMessageEffect extends TacticsEffect {
  const TacticsShowMessageEffect(this.message, {this.isError = false});

  final String message;
  final bool isError;
}
