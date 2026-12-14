import 'package:team_basket/domain/domain.dart';

/// 팀 로스터 탭 일회성 사이드 이펙트 (`sealed class`).
sealed class RosterEffect {
  const RosterEffect();
}

final class RosterShowFormModalEffect extends RosterEffect {
  const RosterShowFormModalEffect({this.initialPlayer});

  final RosterPlayer? initialPlayer;
}

final class RosterConfirmDeleteEffect extends RosterEffect {
  const RosterConfirmDeleteEffect(this.player);

  final RosterPlayer player;
}

final class RosterShowMessageEffect extends RosterEffect {
  const RosterShowMessageEffect(this.message, {this.isError = false});

  final String message;
  final bool isError;
}
