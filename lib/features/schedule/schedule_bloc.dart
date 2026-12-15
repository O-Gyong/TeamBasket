import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/schedule/schedule_effect.dart';
import 'package:team_basket/features/schedule/schedule_intent.dart';
import 'package:team_basket/features/schedule/schedule_state.dart';

/// 대회 일정 MVI Bloc (Domain Repository + UseCase만 의존 — Data/Firebase 직접 의존 0건).
class ScheduleBloc
    extends MviBloc<ScheduleIntent, ScheduleState, ScheduleEffect> {
  ScheduleBloc({
    required TeamDataRepository repository,
    this._autoFinishPastGames = const AutoFinishPastGames(),
    FilterAndSortSchedule filterAndSort = const FilterAndSortSchedule(),
    DateTime? now,
  }) : _repository = repository,
       _filterAndSort = filterAndSort,
       _clockNow = now,
       super(
         ScheduleState(
           allGames: repository.currentSnapshot.schedule,
           filteredGames: filterAndSort(
             repository.currentSnapshot.schedule,
             filter: ScheduleFilter.all,
             now: now,
           ),
           activeFilter: ScheduleFilter.all,
           isSaving: false,
         ),
       ) {
    on<ScheduleStarted>(_onStarted);
    on<ScheduleSnapshotUpdated>(_onSnapshotUpdated);
    on<ScheduleFilterChanged>(_onFilterChanged);
    on<ScheduleOpenCreateModalRequested>(_onOpenCreateModal);
    on<ScheduleOpenEditModalRequested>(_onOpenEditModal);
    on<ScheduleGameSaved>(_onGameSaved);
    on<ScheduleDeleteRequested>(_onDeleteRequested);
    on<ScheduleDeleteConfirmed>(_onDeleteConfirmed);
    on<ScheduleOpenMapRequested>(_onOpenMapRequested);
  }

  final TeamDataRepository _repository;
  final AutoFinishPastGames _autoFinishPastGames;
  final FilterAndSortSchedule _filterAndSort;
  final DateTime? _clockNow;

  StreamSubscription<TeamSnapshot>? _subscription;

  DateTime get _now => _clockNow ?? DateTime.now();

  Future<void> _onStarted(
    ScheduleStarted event,
    Emitter<ScheduleState> emit,
  ) async {
    await _syncAndAutoFinish(_repository.currentSnapshot.schedule, emit);
    await _subscription?.cancel();
    _subscription = _repository.watchSnapshot().listen((snapshot) {
      if (!isClosed) {
        dispatch(ScheduleSnapshotUpdated(snapshot));
      }
    });
  }

  Future<void> _onSnapshotUpdated(
    ScheduleSnapshotUpdated event,
    Emitter<ScheduleState> emit,
  ) async {
    await _syncAndAutoFinish(event.snapshot.schedule, emit);
  }

  Future<void> _syncAndAutoFinish(
    List<ScheduleGame> incoming,
    Emitter<ScheduleState> emit,
  ) async {
    final autoResult = _autoFinishPastGames(incoming, now: _now);
    final effectiveGames = autoResult.games;

    emit(
      state.copyWith(
        allGames: effectiveGames,
        filteredGames: _filterAndSort(
          effectiveGames,
          filter: state.activeFilter,
          now: _now,
        ),
      ),
    );

    if (autoResult.changed) {
      // 바뀐 경기만 항목 단위로 저장합니다 (다른 멤버의 변경을 덮어쓰지 않음).
      final before = {for (final game in incoming) game.id: game};
      final changedGames = effectiveGames
          .where((game) => before[game.id] != game)
          .toList(growable: false);
      await _repository.upsertItems(changedGames);
    }
  }

  void _onFilterChanged(
    ScheduleFilterChanged event,
    Emitter<ScheduleState> emit,
  ) {
    emit(
      state.copyWith(
        activeFilter: event.filter,
        filteredGames: _filterAndSort(
          state.allGames,
          filter: event.filter,
          now: _now,
        ),
      ),
    );
  }

  void _onOpenCreateModal(
    ScheduleOpenCreateModalRequested event,
    Emitter<ScheduleState> emit,
  ) {
    emitEffect(const ScheduleShowFormModalEffect());
  }

  void _onOpenEditModal(
    ScheduleOpenEditModalRequested event,
    Emitter<ScheduleState> emit,
  ) {
    emitEffect(ScheduleShowFormModalEffect(initialGame: event.game));
  }

  Future<void> _onGameSaved(
    ScheduleGameSaved event,
    Emitter<ScheduleState> emit,
  ) async {
    emit(state.copyWith(isSaving: true));
    try {
      final current = List<ScheduleGame>.from(state.allGames);
      final incoming = event.game;
      final isEdit = incoming.id.isNotEmpty;
      final saved = isEdit
          ? incoming
          : incoming.copyWith(id: _repository.newItemId());

      final idx = current.indexWhere((g) => g.id == saved.id);
      if (idx != -1) {
        current[idx] = saved;
      } else {
        current.add(saved);
      }

      await _repository.upsertItem(saved);
      emit(
        state.copyWith(
          allGames: List.unmodifiable(current),
          filteredGames: _filterAndSort(
            current,
            filter: state.activeFilter,
            now: _now,
          ),
          isSaving: false,
        ),
      );
      emitEffect(
        ScheduleShowMessageEffect(
          isEdit ? '경기 일정이 수정되었습니다.' : '새 경기 일정이 등록되었습니다.',
        ),
      );
    } catch (e) {
      emit(state.copyWith(isSaving: false));
      emitEffect(ScheduleShowMessageEffect('일정 저장에 실패했습니다: $e', isError: true));
    }
  }

  void _onDeleteRequested(
    ScheduleDeleteRequested event,
    Emitter<ScheduleState> emit,
  ) {
    // 본인 작성 항목만, 팀장·운영진은 모든 항목을 삭제할 수 있습니다 (설계 문서 6장).
    if (!_repository.currentSnapshot.canDelete(event.game)) {
      emitEffect(
        const ScheduleShowMessageEffect(
          TeamPermissions.deleteDeniedMessage,
          isError: true,
        ),
      );
      return;
    }
    emitEffect(ScheduleConfirmDeleteEffect(event.game));
  }

  Future<void> _onDeleteConfirmed(
    ScheduleDeleteConfirmed event,
    Emitter<ScheduleState> emit,
  ) async {
    emit(state.copyWith(isSaving: true));
    try {
      final next = state.allGames
          .where((g) => g.id != event.gameId)
          .toList(growable: false);
      await _repository.deleteItem(TeamDataKey.schedule, event.gameId);
      emit(
        state.copyWith(
          allGames: next,
          filteredGames: _filterAndSort(
            next,
            filter: state.activeFilter,
            now: _now,
          ),
          isSaving: false,
        ),
      );
      emitEffect(const ScheduleShowMessageEffect('경기 일정이 삭제되었습니다.'));
    } catch (e) {
      emit(state.copyWith(isSaving: false));
      emitEffect(ScheduleShowMessageEffect('일정 삭제에 실패했습니다: $e', isError: true));
    }
  }

  void _onOpenMapRequested(
    ScheduleOpenMapRequested event,
    Emitter<ScheduleState> emit,
  ) {
    final parsed = parseGameLocation(event.game.location);
    final uri = parsed.naverMapSearchUri;
    if (uri == null) {
      emitEffect(
        const ScheduleShowMessageEffect('검색할 장소 정보가 없습니다.', isError: true),
      );
      return;
    }
    emitEffect(ScheduleOpenExternalUrlEffect(uri));
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
