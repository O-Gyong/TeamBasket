import 'package:team_basket/domain/domain.dart';

/// 전술보드 탭 사용자 액션 및 시스템 입력 Intent (`sealed class`).
sealed class TacticsIntent {
  const TacticsIntent();
}

final class TacticsStarted extends TacticsIntent {
  const TacticsStarted({this.initialTacticId});

  final String? initialTacticId;
}

final class TacticsSnapshotUpdated extends TacticsIntent {
  const TacticsSnapshotUpdated(this.snapshot);

  final TeamSnapshot snapshot;
}

final class TacticsToolModeSelected extends TacticsIntent {
  const TacticsToolModeSelected(this.mode);

  final BoardToolMode mode;
}

final class TacticsDrawToolbarHidden extends TacticsIntent {
  const TacticsDrawToolbarHidden();
}

final class TacticsDrawToolSelected extends TacticsIntent {
  const TacticsDrawToolSelected(this.tool);

  final DrawLineTool tool;
}

final class TacticsDrawColorSelected extends TacticsIntent {
  const TacticsDrawColorSelected(this.colorHex);

  final String colorHex;
}

final class TacticsSettingsPanelToggled extends TacticsIntent {
  const TacticsSettingsPanelToggled();
}

final class TacticsZonesDrawerToggled extends TacticsIntent {
  const TacticsZonesDrawerToggled();
}

final class TacticsBoardCollapseToggled extends TacticsIntent {
  const TacticsBoardCollapseToggled();
}

final class TacticsCourtViewChanged extends TacticsIntent {
  const TacticsCourtViewChanged(this.courtView);

  final String courtView;
}

final class TacticsPortraitToggled extends TacticsIntent {
  const TacticsPortraitToggled();
}

final class TacticsTokensReset extends TacticsIntent {
  const TacticsTokensReset();
}

final class TacticsRoutesCleared extends TacticsIntent {
  const TacticsRoutesCleared();
}

final class TacticsTokenMoved extends TacticsIntent {
  const TacticsTokenMoved({
    required this.tokenId,
    required this.x,
    required this.y,
  });

  final String tokenId;
  final double x;
  final double y;
}

final class TacticsDrawStarted extends TacticsIntent {
  const TacticsDrawStarted(this.startPoint);

  final CourtPoint startPoint;
}

final class TacticsDrawUpdated extends TacticsIntent {
  const TacticsDrawUpdated(this.point);

  final CourtPoint point;
}

final class TacticsDrawEnded extends TacticsIntent {
  const TacticsDrawEnded();
}

final class TacticsRouteErasedAt extends TacticsIntent {
  const TacticsRouteErasedAt(this.routeIndex);

  final int routeIndex;
}

final class TacticsShowCreateFormRequested extends TacticsIntent {
  const TacticsShowCreateFormRequested();
}

final class TacticsHideFormRequested extends TacticsIntent {
  const TacticsHideFormRequested();
}

final class TacticsSelectTacticRequested extends TacticsIntent {
  const TacticsSelectTacticRequested(this.tacticId);

  final String tacticId;
}

final class TacticsCancelSelectionRequested extends TacticsIntent {
  const TacticsCancelSelectionRequested();
}

final class TacticsFormMediaAdded extends TacticsIntent {
  const TacticsFormMediaAdded(this.items);

  final List<MediaItem> items;
}

final class TacticsFormMediaRemoved extends TacticsIntent {
  const TacticsFormMediaRemoved(this.index);

  final int index;
}

final class TacticsSaveRequested extends TacticsIntent {
  const TacticsSaveRequested({
    required this.title,
    required this.desc,
    required this.links,
  });

  final String title;
  final String desc;
  final List<String> links;
}

final class TacticsDeleteRequested extends TacticsIntent {
  const TacticsDeleteRequested(this.tactic);

  final TacticItem tactic;
}

final class TacticsDeleteConfirmed extends TacticsIntent {
  const TacticsDeleteConfirmed(this.tacticId);

  final String tacticId;
}

final class TacticsOpenLinkRequested extends TacticsIntent {
  const TacticsOpenLinkRequested(this.rawUrl);

  final String rawUrl;
}
