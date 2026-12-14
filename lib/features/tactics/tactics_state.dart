import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/domain.dart';

/// 전술보드 탭 MVI 단일 불변 UI 상태.
class TacticsState extends Equatable {
  const TacticsState({
    required this.tactics,
    required this.courtView,
    required this.tokens,
    required this.routes,
    this.activeRoute,
    this.selectedTacticId,
    this.toolMode = BoardToolMode.move,
    this.drawTool = DrawLineTool.arrow,
    this.drawColorHex = '#08541c',
    this.showDrawToolbar = false,
    this.showSettingsPanel = false,
    this.isPortrait = false,
    this.showZonesDrawer = false,
    this.isBoardCollapsed = false,
    this.isFormVisible = false,
    this.formRevision = 0,
    this.formTitle = '',
    this.formDesc = '',
    this.formLinks = const [],
    this.formMedia = const [],
    this.isUploading = false,
  });

  final List<TacticItem> tactics;
  final String? selectedTacticId;
  final String courtView;
  final List<TacticToken> tokens;
  final List<TacticRoute> routes;
  final TacticRoute? activeRoute;

  final BoardToolMode toolMode;
  final DrawLineTool drawTool;
  final String drawColorHex;
  final bool showDrawToolbar;
  final bool showSettingsPanel;
  final bool isPortrait;
  final bool showZonesDrawer;
  final bool isBoardCollapsed;

  final bool isFormVisible;
  final int formRevision;
  final String formTitle;
  final String formDesc;
  final List<String> formLinks;
  final List<MediaItem> formMedia;
  final bool isUploading;

  TacticItem? get selectedTactic {
    final id = selectedTacticId;
    if (id == null) return null;
    for (final t in tactics) {
      if (t.id == id) return t;
    }
    return null;
  }

  TacticsState copyWith({
    List<TacticItem>? tactics,
    String? selectedTacticId,
    bool clearSelectedTactic = false,
    String? courtView,
    List<TacticToken>? tokens,
    List<TacticRoute>? routes,
    TacticRoute? activeRoute,
    bool clearActiveRoute = false,
    BoardToolMode? toolMode,
    DrawLineTool? drawTool,
    String? drawColorHex,
    bool? showDrawToolbar,
    bool? showSettingsPanel,
    bool? isPortrait,
    bool? showZonesDrawer,
    bool? isBoardCollapsed,
    bool? isFormVisible,
    int? formRevision,
    String? formTitle,
    String? formDesc,
    List<String>? formLinks,
    List<MediaItem>? formMedia,
    bool? isUploading,
  }) {
    return TacticsState(
      tactics: tactics ?? this.tactics,
      selectedTacticId: clearSelectedTactic
          ? null
          : (selectedTacticId ?? this.selectedTacticId),
      courtView: courtView ?? this.courtView,
      tokens: tokens ?? this.tokens,
      routes: routes ?? this.routes,
      activeRoute: clearActiveRoute ? null : (activeRoute ?? this.activeRoute),
      toolMode: toolMode ?? this.toolMode,
      drawTool: drawTool ?? this.drawTool,
      drawColorHex: drawColorHex ?? this.drawColorHex,
      showDrawToolbar: showDrawToolbar ?? this.showDrawToolbar,
      showSettingsPanel: showSettingsPanel ?? this.showSettingsPanel,
      isPortrait: isPortrait ?? this.isPortrait,
      showZonesDrawer: showZonesDrawer ?? this.showZonesDrawer,
      isBoardCollapsed: isBoardCollapsed ?? this.isBoardCollapsed,
      isFormVisible: isFormVisible ?? this.isFormVisible,
      formRevision: formRevision ?? this.formRevision,
      formTitle: formTitle ?? this.formTitle,
      formDesc: formDesc ?? this.formDesc,
      formLinks: formLinks ?? this.formLinks,
      formMedia: formMedia ?? this.formMedia,
      isUploading: isUploading ?? this.isUploading,
    );
  }

  @override
  List<Object?> get props => [
    tactics,
    selectedTacticId,
    courtView,
    tokens,
    routes,
    activeRoute,
    toolMode,
    drawTool,
    drawColorHex,
    showDrawToolbar,
    showSettingsPanel,
    isPortrait,
    showZonesDrawer,
    isBoardCollapsed,
    isFormVisible,
    formRevision,
    formTitle,
    formDesc,
    formLinks,
    formMedia,
    isUploading,
  ];
}
