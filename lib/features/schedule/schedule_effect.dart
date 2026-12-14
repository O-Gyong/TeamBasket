import 'package:team_basket/domain/domain.dart';

/// 대회 일정 탭 일회성 사이드 이펙트 (`sealed class`).
sealed class ScheduleEffect {
  const ScheduleEffect();
}

final class ScheduleShowFormModalEffect extends ScheduleEffect {
  const ScheduleShowFormModalEffect({this.initialGame});

  final ScheduleGame? initialGame;
}

final class ScheduleConfirmDeleteEffect extends ScheduleEffect {
  const ScheduleConfirmDeleteEffect(this.game);

  final ScheduleGame game;
}

final class ScheduleOpenExternalUrlEffect extends ScheduleEffect {
  const ScheduleOpenExternalUrlEffect(this.uri);

  final Uri uri;
}

final class ScheduleShowMessageEffect extends ScheduleEffect {
  const ScheduleShowMessageEffect(this.message, {this.isError = false});

  final String message;
  final bool isError;
}
