import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/more/more_effect.dart';
import 'package:team_basket/features/more/more_intent.dart';
import 'package:team_basket/features/more/more_state.dart';

/// '더보기' 허브 MVI Bloc (Domain Repository만 의존).
class MoreBloc extends MviBloc<MoreIntent, MoreState, MoreEffect> {
  MoreBloc({required TeamDataRepository repository})
    : _repository = repository,
      super(_buildState(repository.currentSnapshot)) {
    on<MoreStarted>(_onStarted);
    on<MoreSnapshotUpdated>(_onSnapshotUpdated);
    on<MoreOpenTabRequested>(_onOpenTabRequested);
  }

  final TeamDataRepository _repository;
  StreamSubscription<TeamSnapshot>? _subscription;

  static MoreState _buildState(TeamSnapshot snapshot) {
    final completedSkills = snapshot.skills.where((s) => s.checked).length;
    return MoreState(
      totalSkills: snapshot.skills.length,
      completedSkills: completedSkills,
      rulesCount: snapshot.rules.length,
      isRemoteConnected: snapshot.isRemoteConnected,
    );
  }

  Future<void> _onStarted(MoreStarted event, Emitter<MoreState> emit) async {
    emit(_buildState(_repository.currentSnapshot));
    await _subscription?.cancel();
    _subscription = _repository.watchSnapshot().listen((snapshot) {
      if (!isClosed) {
        dispatch(MoreSnapshotUpdated(snapshot));
      }
    });
  }

  void _onSnapshotUpdated(MoreSnapshotUpdated event, Emitter<MoreState> emit) {
    emit(_buildState(event.snapshot));
  }

  void _onOpenTabRequested(
    MoreOpenTabRequested event,
    Emitter<MoreState> emit,
  ) {
    emitEffect(MoreNavigateToTabEffect(event.tab));
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
