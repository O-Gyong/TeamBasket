import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/rules/rules_effect.dart';
import 'package:team_basket/features/rules/rules_intent.dart';
import 'package:team_basket/features/rules/rules_state.dart';

/// 경기 규칙 탭 MVI Bloc (Domain Repository만 의존 — Data/Firebase 직접 의존 0건).
class RulesBloc extends MviBloc<RulesIntent, RulesState, RulesEffect> {
  RulesBloc({required TeamDataRepository repository})
    : _repository = repository,
      super(
        RulesState(rules: repository.currentSnapshot.rules, isSaving: false),
      ) {
    on<RulesStarted>(_onStarted);
    on<RulesSnapshotUpdated>(_onSnapshotUpdated);
    on<RulesAddRequested>(_onAddRequested);
    on<RulesDeleteRequested>(_onDeleteRequested);
    on<RulesDeleteConfirmed>(_onDeleteConfirmed);
  }

  final TeamDataRepository _repository;
  StreamSubscription<TeamSnapshot>? _subscription;

  Future<void> _onStarted(RulesStarted event, Emitter<RulesState> emit) async {
    emit(state.copyWith(rules: _repository.currentSnapshot.rules));
    await _subscription?.cancel();
    _subscription = _repository.watchSnapshot().listen((snapshot) {
      if (!isClosed) {
        dispatch(RulesSnapshotUpdated(snapshot));
      }
    });
  }

  void _onSnapshotUpdated(
    RulesSnapshotUpdated event,
    Emitter<RulesState> emit,
  ) {
    emit(state.copyWith(rules: event.snapshot.rules));
  }

  Future<void> _onAddRequested(
    RulesAddRequested event,
    Emitter<RulesState> emit,
  ) async {
    final title = event.title.trim();
    final desc = event.desc.trim();

    if (title.isEmpty || desc.isEmpty) {
      emitEffect(
        const RulesShowMessageEffect('규칙 제목과 설명을 모두 입력해주세요.', isError: true),
      );
      return;
    }

    emit(state.copyWith(isSaving: true));
    try {
      final newRule = RuleItem(
        id: _repository.newItemId(),
        title: title,
        desc: desc,
      );
      final next = List<RuleItem>.unmodifiable([...state.rules, newRule]);
      await _repository.upsertItem(newRule);
      emit(state.copyWith(rules: next, isSaving: false));
      emitEffect(const RulesClearInputEffect());
      emitEffect(const RulesShowMessageEffect('로컬 규칙이 추가되었습니다.'));
    } catch (e) {
      emit(state.copyWith(isSaving: false));
      emitEffect(RulesShowMessageEffect('규칙 저장에 실패했습니다: $e', isError: true));
    }
  }

  void _onDeleteRequested(
    RulesDeleteRequested event,
    Emitter<RulesState> emit,
  ) {
    // 본인 작성 항목만, 팀장·운영진은 모든 항목을 삭제할 수 있습니다 (설계 문서 6장).
    if (!_repository.currentSnapshot.canDelete(event.rule)) {
      emitEffect(
        const RulesShowMessageEffect(
          TeamPermissions.deleteDeniedMessage,
          isError: true,
        ),
      );
      return;
    }
    emitEffect(RulesConfirmDeleteEffect(event.rule));
  }

  Future<void> _onDeleteConfirmed(
    RulesDeleteConfirmed event,
    Emitter<RulesState> emit,
  ) async {
    emit(state.copyWith(isSaving: true));
    try {
      final next = state.rules
          .where((r) => r.id != event.ruleId)
          .toList(growable: false);
      await _repository.deleteItem(TeamDataKey.rules, event.ruleId);
      emit(state.copyWith(rules: next, isSaving: false));
      emitEffect(const RulesShowMessageEffect('로컬 규칙이 삭제되었습니다.'));
    } catch (e) {
      emit(state.copyWith(isSaving: false));
      emitEffect(RulesShowMessageEffect('규칙 삭제에 실패했습니다: $e', isError: true));
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
