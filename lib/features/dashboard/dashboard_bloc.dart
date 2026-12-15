import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/dashboard/dashboard_effect.dart';
import 'package:team_basket/features/dashboard/dashboard_intent.dart';
import 'package:team_basket/features/dashboard/dashboard_state.dart';

/// 대시보드 MVI Bloc (Domain Repository + UseCase만 의존 — Data/Firebase 직접 의존 0건).
class DashboardBloc
    extends MviBloc<DashboardIntent, DashboardState, DashboardEffect> {
  DashboardBloc({
    required TeamDataRepository repository,
    ComputeDashboardSummary computeSummary = const ComputeDashboardSummary(),
    DateTime? now,
  }) : _repository = repository,
       _computeSummary = computeSummary,
       _clockNow = now,
       super(
         _buildState(
           snapshot: repository.currentSnapshot,
           computeSummary: computeSummary,
           now: now ?? DateTime.now(),
         ),
       ) {
    on<DashboardStarted>(_onStarted);
    on<DashboardSnapshotUpdated>(_onSnapshotUpdated);
    on<DashboardOpenTabRequested>(_onOpenTabRequested);
    on<DashboardOpenTacticRequested>(_onOpenTacticRequested);
  }

  final TeamDataRepository _repository;
  final ComputeDashboardSummary _computeSummary;
  final DateTime? _clockNow;

  StreamSubscription<TeamSnapshot>? _subscription;

  static DashboardState _buildState({
    required TeamSnapshot snapshot,
    required ComputeDashboardSummary computeSummary,
    required DateTime now,
  }) {
    return DashboardState(
      summary: computeSummary(
        schedule: snapshot.schedule,
        roster: snapshot.roster,
        tactics: snapshot.tactics,
        now: now,
      ),
      isRemoteConnected: snapshot.isRemoteConnected,
      referenceNow: now,
    );
  }

  Future<void> _onStarted(
    DashboardStarted event,
    Emitter<DashboardState> emit,
  ) async {
    emit(
      _buildState(
        snapshot: _repository.currentSnapshot,
        computeSummary: _computeSummary,
        now: _clockNow ?? DateTime.now(),
      ),
    );
    await _subscription?.cancel();
    _subscription = _repository.watchSnapshot().listen((snapshot) {
      if (!isClosed) {
        dispatch(DashboardSnapshotUpdated(snapshot));
      }
    });
  }

  void _onSnapshotUpdated(
    DashboardSnapshotUpdated event,
    Emitter<DashboardState> emit,
  ) {
    emit(
      _buildState(
        snapshot: event.snapshot,
        computeSummary: _computeSummary,
        now: _clockNow ?? DateTime.now(),
      ),
    );
  }

  void _onOpenTabRequested(
    DashboardOpenTabRequested event,
    Emitter<DashboardState> emit,
  ) {
    emitEffect(DashboardNavigateToTabEffect(event.tab));
  }

  void _onOpenTacticRequested(
    DashboardOpenTacticRequested event,
    Emitter<DashboardState> emit,
  ) {
    emitEffect(DashboardNavigateToTacticEffect(event.tacticId));
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
