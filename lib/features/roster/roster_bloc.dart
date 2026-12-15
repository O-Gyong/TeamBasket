import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/roster/roster_effect.dart';
import 'package:team_basket/features/roster/roster_intent.dart';
import 'package:team_basket/features/roster/roster_state.dart';

/// 팀 로스터 탭 MVI Bloc (Domain Repository만 의존 — Data/Firebase 직접 의존 0건).
class RosterBloc extends MviBloc<RosterIntent, RosterState, RosterEffect> {
  RosterBloc({
    required TeamDataRepository repository,
    required this._mediaStorageRepository,
  }) : _repository = repository,
       super(
         RosterState(
           players: _sortPlayers(repository.currentSnapshot.roster),
           lineups: repository.currentSnapshot.lineups,
           isUploading: false,
         ),
       ) {
    on<RosterStarted>(_onStarted);
    on<RosterSnapshotUpdated>(_onSnapshotUpdated);
    on<RosterOpenCreateModalRequested>(_onOpenCreateModal);
    on<RosterOpenEditModalRequested>(_onOpenEditModal);
    on<RosterPlayerSaved>(_onPlayerSaved);
    on<RosterDeleteRequested>(_onDeleteRequested);
    on<RosterDeleteConfirmed>(_onDeleteConfirmed);
  }

  final TeamDataRepository _repository;
  final MediaStorageRepository _mediaStorageRepository;
  StreamSubscription<TeamSnapshot>? _subscription;

  static List<RosterPlayer> _sortPlayers(List<RosterPlayer> players) {
    final sorted = List<RosterPlayer>.from(players)
      ..sort((a, b) => a.name.compareTo(b.name));
    return List.unmodifiable(sorted);
  }

  Future<void> _onStarted(
    RosterStarted event,
    Emitter<RosterState> emit,
  ) async {
    final snap = _repository.currentSnapshot;
    emit(
      state.copyWith(players: _sortPlayers(snap.roster), lineups: snap.lineups),
    );
    await _subscription?.cancel();
    _subscription = _repository.watchSnapshot().listen((snapshot) {
      if (!isClosed) {
        dispatch(RosterSnapshotUpdated(snapshot));
      }
    });
  }

  void _onSnapshotUpdated(
    RosterSnapshotUpdated event,
    Emitter<RosterState> emit,
  ) {
    emit(
      state.copyWith(
        players: _sortPlayers(event.snapshot.roster),
        lineups: event.snapshot.lineups,
      ),
    );
  }

  void _onOpenCreateModal(
    RosterOpenCreateModalRequested event,
    Emitter<RosterState> emit,
  ) {
    emitEffect(const RosterShowFormModalEffect());
  }

  void _onOpenEditModal(
    RosterOpenEditModalRequested event,
    Emitter<RosterState> emit,
  ) {
    emitEffect(RosterShowFormModalEffect(initialPlayer: event.player));
  }

  Future<void> _onPlayerSaved(
    RosterPlayerSaved event,
    Emitter<RosterState> emit,
  ) async {
    emit(state.copyWith(isUploading: true));
    try {
      final draft = event.player;
      final uploadedMedia = await _mediaStorageRepository.uploadMediaItems(
        draft.media,
      );

      final current = List<RosterPlayer>.from(state.players);
      final isEdit = draft.id.isNotEmpty;

      if (isEdit) {
        final idx = current.indexWhere((p) => p.id == draft.id);
        final updated = draft.copyWith(
          name: draft.name.trim(),
          number: draft.number.trim(),
          position: draft.position.trim(),
          media: uploadedMedia,
        );
        if (idx != -1) {
          current[idx] = current[idx].copyWith(
            name: updated.name,
            number: updated.number,
            position: updated.position,
            media: uploadedMedia,
          );
        } else {
          current.add(updated);
        }
      } else {
        final created = RosterPlayer(
          id: _repository.newItemId(),
          name: draft.name.trim(),
          number: draft.number.trim(),
          position: draft.position.trim(),
          height: draft.height.trim(),
          strengths: draft.strengths.trim(),
          media: uploadedMedia,
        );
        current.add(created);
      }

      final savedId = isEdit ? draft.id : current.last.id;
      final sorted = _sortPlayers(current);
      await _repository.upsertItem(current.firstWhere((p) => p.id == savedId));
      emit(state.copyWith(players: sorted, isUploading: false));
      emitEffect(
        RosterShowMessageEffect(
          isEdit ? '선수 정보가 수정되었습니다.' : '새 선수가 로스터에 등록되었습니다.',
        ),
      );
    } catch (e) {
      emit(state.copyWith(isUploading: false));
      emitEffect(
        RosterShowMessageEffect('선수 저장/업로드에 실패했습니다: $e', isError: true),
      );
    }
  }

  void _onDeleteRequested(
    RosterDeleteRequested event,
    Emitter<RosterState> emit,
  ) {
    // 본인 작성 항목만, 팀장·운영진은 모든 항목을 삭제할 수 있습니다 (설계 문서 6장).
    if (!_repository.currentSnapshot.canDelete(event.player)) {
      emitEffect(
        const RosterShowMessageEffect(
          TeamPermissions.deleteDeniedMessage,
          isError: true,
        ),
      );
      return;
    }
    emitEffect(RosterConfirmDeleteEffect(event.player));
  }

  Future<void> _onDeleteConfirmed(
    RosterDeleteConfirmed event,
    Emitter<RosterState> emit,
  ) async {
    emit(state.copyWith(isUploading: true));
    try {
      final next = _sortPlayers(
        state.players.where((p) => p.id != event.playerId).toList(),
      );
      await _repository.deleteItem(TeamDataKey.roster, event.playerId);
      emit(state.copyWith(players: next, isUploading: false));
      emitEffect(const RosterShowMessageEffect('선수가 로스터에서 삭제되었습니다.'));
    } catch (e) {
      emit(state.copyWith(isUploading: false));
      emitEffect(RosterShowMessageEffect('선수 삭제에 실패했습니다: $e', isError: true));
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
