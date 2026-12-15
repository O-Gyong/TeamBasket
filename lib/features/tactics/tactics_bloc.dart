import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/tactics/tactics_effect.dart';
import 'package:team_basket/features/tactics/tactics_intent.dart';
import 'package:team_basket/features/tactics/tactics_state.dart';

/// 인터랙티브 전술보드 MVI Bloc (Domain Repository + UseCase만 의존 — Data/Firebase 직접 의존 0건).
class TacticsBloc extends MviBloc<TacticsIntent, TacticsState, TacticsEffect> {
  TacticsBloc({
    required TeamDataRepository repository,
    required this._mediaStorageRepository,
  }) : _repository = repository,
       super(
         TacticsState(
           tactics: repository.currentSnapshot.tactics,
           courtView: 'half',
           tokens: DefaultTeamData.halfCourtTokens,
           routes: const [],
         ),
       ) {
    on<TacticsStarted>(_onStarted);
    on<TacticsSnapshotUpdated>(_onSnapshotUpdated);
    on<TacticsToolModeSelected>(_onToolModeSelected);
    on<TacticsDrawToolbarHidden>(_onDrawToolbarHidden);
    on<TacticsDrawToolSelected>(_onDrawToolSelected);
    on<TacticsDrawColorSelected>(_onDrawColorSelected);
    on<TacticsSettingsPanelToggled>(_onSettingsPanelToggled);
    on<TacticsZonesDrawerToggled>(_onZonesDrawerToggled);
    on<TacticsBoardCollapseToggled>(_onBoardCollapseToggled);
    on<TacticsCourtViewChanged>(_onCourtViewChanged);
    on<TacticsPortraitToggled>(_onPortraitToggled);
    on<TacticsTokensReset>(_onTokensReset);
    on<TacticsRoutesCleared>(_onRoutesCleared);
    on<TacticsTokenMoved>(_onTokenMoved);
    on<TacticsDrawStarted>(_onDrawStarted);
    on<TacticsDrawUpdated>(_onDrawUpdated);
    on<TacticsDrawEnded>(_onDrawEnded);
    on<TacticsRouteErasedAt>(_onRouteErasedAt);
    on<TacticsShowCreateFormRequested>(_onShowCreateForm);
    on<TacticsHideFormRequested>(_onHideForm);
    on<TacticsSelectTacticRequested>(_onSelectTactic);
    on<TacticsCancelSelectionRequested>(_onCancelSelection);
    on<TacticsFormMediaAdded>(_onFormMediaAdded);
    on<TacticsFormMediaRemoved>(_onFormMediaRemoved);
    on<TacticsSaveRequested>(_onSaveRequested);
    on<TacticsDeleteRequested>(_onDeleteRequested);
    on<TacticsDeleteConfirmed>(_onDeleteConfirmed);
    on<TacticsOpenLinkRequested>(_onOpenLinkRequested);
  }

  final TeamDataRepository _repository;
  final MediaStorageRepository _mediaStorageRepository;
  StreamSubscription<TeamSnapshot>? _subscription;

  Future<void> _onStarted(
    TacticsStarted event,
    Emitter<TacticsState> emit,
  ) async {
    final tactics = _repository.currentSnapshot.tactics;
    emit(state.copyWith(tactics: tactics));

    if (event.initialTacticId != null) {
      _loadTacticById(event.initialTacticId!, tactics, emit);
    }

    await _subscription?.cancel();
    _subscription = _repository.watchSnapshot().listen((snapshot) {
      if (!isClosed) {
        dispatch(TacticsSnapshotUpdated(snapshot));
      }
    });
  }

  void _onSnapshotUpdated(
    TacticsSnapshotUpdated event,
    Emitter<TacticsState> emit,
  ) {
    final tactics = event.snapshot.tactics;
    final selectedExists =
        state.selectedTacticId != null &&
        tactics.any((t) => t.id == state.selectedTacticId);
    emit(
      state.copyWith(
        tactics: tactics,
        clearSelectedTactic: state.selectedTacticId != null && !selectedExists,
      ),
    );
  }

  void _onToolModeSelected(
    TacticsToolModeSelected event,
    Emitter<TacticsState> emit,
  ) {
    if (event.mode == BoardToolMode.draw) {
      final alreadyDrawing = state.toolMode == BoardToolMode.draw;
      emit(
        state.copyWith(
          toolMode: BoardToolMode.draw,
          showDrawToolbar: alreadyDrawing ? !state.showDrawToolbar : true,
          showSettingsPanel: false,
          clearActiveRoute: true,
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        toolMode: event.mode,
        showDrawToolbar: false,
        showSettingsPanel: false,
        clearActiveRoute: true,
      ),
    );
  }

  void _onDrawToolbarHidden(
    TacticsDrawToolbarHidden event,
    Emitter<TacticsState> emit,
  ) {
    emit(state.copyWith(showDrawToolbar: false));
  }

  void _onDrawToolSelected(
    TacticsDrawToolSelected event,
    Emitter<TacticsState> emit,
  ) {
    emit(state.copyWith(drawTool: event.tool));
  }

  void _onDrawColorSelected(
    TacticsDrawColorSelected event,
    Emitter<TacticsState> emit,
  ) {
    emit(state.copyWith(drawColorHex: event.colorHex));
  }

  void _onSettingsPanelToggled(
    TacticsSettingsPanelToggled event,
    Emitter<TacticsState> emit,
  ) {
    emit(
      state.copyWith(
        showSettingsPanel: !state.showSettingsPanel,
        showDrawToolbar: false,
      ),
    );
  }

  void _onZonesDrawerToggled(
    TacticsZonesDrawerToggled event,
    Emitter<TacticsState> emit,
  ) {
    emit(state.copyWith(showZonesDrawer: !state.showZonesDrawer));
  }

  void _onBoardCollapseToggled(
    TacticsBoardCollapseToggled event,
    Emitter<TacticsState> emit,
  ) {
    emit(state.copyWith(isBoardCollapsed: !state.isBoardCollapsed));
  }

  void _onCourtViewChanged(
    TacticsCourtViewChanged event,
    Emitter<TacticsState> emit,
  ) {
    final targetView = event.courtView == 'full' ? 'full' : 'half';
    if (targetView == state.courtView) return;

    final converted = convertCourtViewCoordinates(
      fromView: state.courtView,
      toView: targetView,
      tokens: state.tokens,
      routes: state.routes,
    );

    emit(
      state.copyWith(
        courtView: targetView,
        tokens: converted.tokens,
        routes: converted.routes,
        clearActiveRoute: true,
      ),
    );
  }

  void _onPortraitToggled(
    TacticsPortraitToggled event,
    Emitter<TacticsState> emit,
  ) {
    emit(state.copyWith(isPortrait: !state.isPortrait));
  }

  void _onTokensReset(TacticsTokensReset event, Emitter<TacticsState> emit) {
    final defaults = state.courtView == 'full'
        ? DefaultTeamData.fullCourtTokens
        : DefaultTeamData.halfCourtTokens;
    emit(state.copyWith(tokens: defaults));
  }

  void _onRoutesCleared(
    TacticsRoutesCleared event,
    Emitter<TacticsState> emit,
  ) {
    emit(state.copyWith(routes: const [], clearActiveRoute: true));
  }

  void _onTokenMoved(TacticsTokenMoved event, Emitter<TacticsState> emit) {
    final clampedX = double.parse(event.x.clamp(2.0, 98.0).toStringAsFixed(2));
    final clampedY = double.parse(event.y.clamp(2.0, 98.0).toStringAsFixed(2));
    final updated = state.tokens
        .map(
          (t) =>
              t.id == event.tokenId ? t.copyWith(x: clampedX, y: clampedY) : t,
        )
        .toList(growable: false);
    emit(state.copyWith(tokens: updated));
  }

  void _onDrawStarted(TacticsDrawStarted event, Emitter<TacticsState> emit) {
    if (state.toolMode != BoardToolMode.draw) return;
    emit(
      state.copyWith(
        activeRoute: TacticRoute(
          points: [event.startPoint],
          color: state.drawColorHex,
          tool: state.drawTool.value,
        ),
      ),
    );
  }

  void _onDrawUpdated(TacticsDrawUpdated event, Emitter<TacticsState> emit) {
    final active = state.activeRoute;
    if (state.toolMode != BoardToolMode.draw || active == null) return;
    final last = active.points.last;
    if (!exceedsDrawPointThreshold(last, event.point)) return;

    emit(
      state.copyWith(
        activeRoute: TacticRoute(
          points: List<CourtPoint>.unmodifiable([
            ...active.points,
            event.point,
          ]),
          color: active.color,
          tool: active.tool,
        ),
      ),
    );
  }

  void _onDrawEnded(TacticsDrawEnded event, Emitter<TacticsState> emit) {
    final active = state.activeRoute;
    if (active == null) return;

    if (active.points.length >= 2) {
      emit(
        state.copyWith(
          routes: List<TacticRoute>.unmodifiable([...state.routes, active]),
          clearActiveRoute: true,
        ),
      );
    } else {
      emit(state.copyWith(clearActiveRoute: true));
    }
  }

  void _onRouteErasedAt(
    TacticsRouteErasedAt event,
    Emitter<TacticsState> emit,
  ) {
    if (event.routeIndex < 0 || event.routeIndex >= state.routes.length) return;
    final next = List<TacticRoute>.from(state.routes)
      ..removeAt(event.routeIndex);
    emit(state.copyWith(routes: List<TacticRoute>.unmodifiable(next)));
  }

  void _onShowCreateForm(
    TacticsShowCreateFormRequested event,
    Emitter<TacticsState> emit,
  ) {
    emit(
      state.copyWith(
        clearSelectedTactic: true,
        isFormVisible: true,
        formRevision: state.formRevision + 1,
        formTitle: '',
        formDesc: '',
        formLinks: const [],
        formMedia: const [],
      ),
    );
  }

  void _onHideForm(TacticsHideFormRequested event, Emitter<TacticsState> emit) {
    emit(state.copyWith(isFormVisible: false));
  }

  void _onSelectTactic(
    TacticsSelectTacticRequested event,
    Emitter<TacticsState> emit,
  ) {
    _loadTacticById(event.tacticId, state.tactics, emit);
  }

  void _loadTacticById(
    String tacticId,
    List<TacticItem> tactics,
    Emitter<TacticsState> emit,
  ) {
    TacticItem? tactic;
    for (final t in tactics) {
      if (t.id == tacticId) {
        tactic = t;
        break;
      }
    }
    if (tactic == null) return;

    final view = tactic.courtView == 'full' ? 'full' : 'half';
    final loadedTokens = tactic.tokens.isNotEmpty
        ? tactic.tokens
        : (view == 'full'
              ? DefaultTeamData.fullCourtTokens
              : DefaultTeamData.halfCourtTokens);

    emit(
      state.copyWith(
        selectedTacticId: tactic.id,
        courtView: view,
        tokens: loadedTokens,
        routes: tactic.routes,
        clearActiveRoute: true,
        isBoardCollapsed: false,
        isFormVisible: true,
        formRevision: state.formRevision + 1,
        formTitle: tactic.title,
        formDesc: tactic.desc,
        formLinks: tactic.links,
        formMedia: tactic.media,
      ),
    );
  }

  void _onCancelSelection(
    TacticsCancelSelectionRequested event,
    Emitter<TacticsState> emit,
  ) {
    emit(
      state.copyWith(
        clearSelectedTactic: true,
        isFormVisible: false,
        formRevision: state.formRevision + 1,
        formTitle: '',
        formDesc: '',
        formLinks: const [],
        formMedia: const [],
        routes: const [],
        clearActiveRoute: true,
        tokens: state.courtView == 'full'
            ? DefaultTeamData.fullCourtTokens
            : DefaultTeamData.halfCourtTokens,
      ),
    );
  }

  void _onFormMediaAdded(
    TacticsFormMediaAdded event,
    Emitter<TacticsState> emit,
  ) {
    if (event.items.isEmpty) return;
    emit(
      state.copyWith(
        formMedia: List<MediaItem>.unmodifiable([
          ...state.formMedia,
          ...event.items,
        ]),
      ),
    );
  }

  void _onFormMediaRemoved(
    TacticsFormMediaRemoved event,
    Emitter<TacticsState> emit,
  ) {
    if (event.index < 0 || event.index >= state.formMedia.length) return;
    final next = List<MediaItem>.from(state.formMedia)..removeAt(event.index);
    emit(state.copyWith(formMedia: List<MediaItem>.unmodifiable(next)));
  }

  Future<void> _onSaveRequested(
    TacticsSaveRequested event,
    Emitter<TacticsState> emit,
  ) async {
    final title = event.title.trim();
    if (title.isEmpty) {
      emitEffect(
        const TacticsShowMessageEffect('전술 이름을 입력해주세요.', isError: true),
      );
      return;
    }

    emit(state.copyWith(isUploading: true));
    try {
      final uploadedMedia = await _mediaStorageRepository.uploadMediaItems(
        state.formMedia,
      );
      final normalizedLinks = event.links
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);

      final current = List<TacticItem>.from(state.tactics);
      final editingId = state.selectedTacticId;
      final existingIdx = editingId != null
          ? current.indexWhere((t) => t.id == editingId)
          : -1;

      final isUpdate = existingIdx != -1;
      if (isUpdate) {
        current[existingIdx] = TacticItem(
          id: editingId!,
          title: title,
          desc: event.desc.trim(),
          links: normalizedLinks,
          courtView: state.courtView,
          tokens: state.tokens,
          routes: state.routes,
          media: uploadedMedia,
        );
      } else {
        current.add(
          TacticItem(
            id: _repository.newItemId(),
            title: title,
            desc: event.desc.trim(),
            links: normalizedLinks,
            courtView: state.courtView,
            tokens: state.tokens,
            routes: state.routes,
            media: uploadedMedia,
          ),
        );
      }

      final savedId = isUpdate ? editingId : current.last.id;
      await _repository.upsertItem(current.firstWhere((t) => t.id == savedId));
      emit(
        state.copyWith(
          tactics: List<TacticItem>.unmodifiable(current),
          clearSelectedTactic: true,
          isFormVisible: false,
          formRevision: state.formRevision + 1,
          formTitle: '',
          formDesc: '',
          formLinks: const [],
          formMedia: const [],
          isUploading: false,
        ),
      );
      emitEffect(
        TacticsShowMessageEffect(
          isUpdate
              ? "'$title' 전술 정보와 토큰 위치가 업데이트되었습니다."
              : "'$title' 새로운 전술이 저장되었습니다.",
        ),
      );
    } catch (e) {
      emit(state.copyWith(isUploading: false));
      emitEffect(
        TacticsShowMessageEffect('전술 저장/업로드에 실패했습니다: $e', isError: true),
      );
    }
  }

  void _onDeleteRequested(
    TacticsDeleteRequested event,
    Emitter<TacticsState> emit,
  ) {
    // 본인 작성 항목만, 팀장·운영진은 모든 항목을 삭제할 수 있습니다 (설계 문서 6장).
    if (!_repository.currentSnapshot.canDelete(event.tactic)) {
      emitEffect(
        const TacticsShowMessageEffect(
          TeamPermissions.deleteDeniedMessage,
          isError: true,
        ),
      );
      return;
    }
    emitEffect(TacticsConfirmDeleteEffect(event.tactic));
  }

  Future<void> _onDeleteConfirmed(
    TacticsDeleteConfirmed event,
    Emitter<TacticsState> emit,
  ) async {
    emit(state.copyWith(isUploading: true));
    try {
      final next = state.tactics
          .where((t) => t.id != event.tacticId)
          .toList(growable: false);
      final wasSelected = state.selectedTacticId == event.tacticId;
      await _repository.deleteItem(TeamDataKey.tactics, event.tacticId);
      emit(
        state.copyWith(
          tactics: next,
          clearSelectedTactic: wasSelected,
          isFormVisible: wasSelected ? false : state.isFormVisible,
          formRevision: wasSelected
              ? state.formRevision + 1
              : state.formRevision,
          isUploading: false,
        ),
      );
      emitEffect(const TacticsShowMessageEffect('전술이 삭제되었습니다.'));
    } catch (e) {
      emit(state.copyWith(isUploading: false));
      emitEffect(TacticsShowMessageEffect('전술 삭제에 실패했습니다: $e', isError: true));
    }
  }

  void _onOpenLinkRequested(
    TacticsOpenLinkRequested event,
    Emitter<TacticsState> emit,
  ) {
    final uri = normalizeExternalLink(event.rawUrl);
    if (uri == null) {
      emitEffect(
        const TacticsShowMessageEffect('올바른 링크 주소가 아닙니다.', isError: true),
      );
      return;
    }
    emitEffect(TacticsOpenExternalUrlEffect(uri));
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
