import 'package:team_basket/domain/domain.dart';

/// 대회 일정 탭 사용자 액션 및 시스템 입력 Intent (`sealed class`).
sealed class ScheduleIntent {
  const ScheduleIntent();
}

final class ScheduleStarted extends ScheduleIntent {
  const ScheduleStarted();
}

final class ScheduleSnapshotUpdated extends ScheduleIntent {
  const ScheduleSnapshotUpdated(this.snapshot);

  final TeamSnapshot snapshot;
}

final class ScheduleFilterChanged extends ScheduleIntent {
  const ScheduleFilterChanged(this.filter);

  final ScheduleFilter filter;
}

final class ScheduleOpenCreateModalRequested extends ScheduleIntent {
  const ScheduleOpenCreateModalRequested();
}

final class ScheduleOpenEditModalRequested extends ScheduleIntent {
  const ScheduleOpenEditModalRequested(this.game);

  final ScheduleGame game;
}

final class ScheduleGameSaved extends ScheduleIntent {
  const ScheduleGameSaved(this.game);

  final ScheduleGame game;
}

final class ScheduleDeleteRequested extends ScheduleIntent {
  const ScheduleDeleteRequested(this.game);

  final ScheduleGame game;
}

final class ScheduleDeleteConfirmed extends ScheduleIntent {
  const ScheduleDeleteConfirmed(this.gameId);

  final String gameId;
}

final class ScheduleOpenMapRequested extends ScheduleIntent {
  const ScheduleOpenMapRequested(this.game);

  final ScheduleGame game;
}
