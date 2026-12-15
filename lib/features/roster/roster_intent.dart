import 'package:team_basket/domain/domain.dart';

/// 팀 로스터 탭 사용자 액션 및 시스템 입력 Intent (`sealed class`).
sealed class RosterIntent {
  const RosterIntent();
}

final class RosterStarted extends RosterIntent {
  const RosterStarted();
}

final class RosterSnapshotUpdated extends RosterIntent {
  const RosterSnapshotUpdated(this.snapshot);

  final TeamSnapshot snapshot;
}

final class RosterOpenCreateModalRequested extends RosterIntent {
  const RosterOpenCreateModalRequested();
}

final class RosterOpenEditModalRequested extends RosterIntent {
  const RosterOpenEditModalRequested(this.player);

  final RosterPlayer player;
}

final class RosterPlayerSaved extends RosterIntent {
  const RosterPlayerSaved(this.player);

  final RosterPlayer player;
}

final class RosterDeleteRequested extends RosterIntent {
  const RosterDeleteRequested(this.player);

  final RosterPlayer player;
}

final class RosterDeleteConfirmed extends RosterIntent {
  const RosterDeleteConfirmed(this.playerId);

  final String playerId;
}
