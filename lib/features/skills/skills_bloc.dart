import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/skills/skills_effect.dart';
import 'package:team_basket/features/skills/skills_intent.dart';
import 'package:team_basket/features/skills/skills_state.dart';

/// 스킬 탭 MVI Bloc (Domain Repository + UseCase만 의존 — Data/Firebase 직접 의존 0건).
class SkillsBloc extends MviBloc<SkillsIntent, SkillsState, SkillsEffect> {
  SkillsBloc({
    required TeamDataRepository repository,
    required this._mediaStorageRepository,
    GroupSkillsByCategory groupSkills = const GroupSkillsByCategory(),
  }) : _repository = repository,
       _groupSkills = groupSkills,
       super(
         SkillsState(
           allSkills: repository.currentSnapshot.skills,
           groups: groupSkills(repository.currentSnapshot.skills),
           isUploading: false,
         ),
       ) {
    on<SkillsStarted>(_onStarted);
    on<SkillsSnapshotUpdated>(_onSnapshotUpdated);
    on<SkillsOpenCreateModalRequested>(_onOpenCreateModal);
    on<SkillsOpenEditModalRequested>(_onOpenEditModal);
    on<SkillsSaved>(_onSaved);
    on<SkillsDeleteRequested>(_onDeleteRequested);
    on<SkillsDeleteConfirmed>(_onDeleteConfirmed);
    on<SkillsOpenLinkRequested>(_onOpenLinkRequested);
  }

  final TeamDataRepository _repository;
  final MediaStorageRepository _mediaStorageRepository;
  final GroupSkillsByCategory _groupSkills;

  StreamSubscription<TeamSnapshot>? _subscription;

  Future<void> _onStarted(
    SkillsStarted event,
    Emitter<SkillsState> emit,
  ) async {
    final skills = _repository.currentSnapshot.skills;
    emit(state.copyWith(allSkills: skills, groups: _groupSkills(skills)));

    await _subscription?.cancel();
    _subscription = _repository.watchSnapshot().listen((snapshot) {
      if (!isClosed) {
        dispatch(SkillsSnapshotUpdated(snapshot));
      }
    });
  }

  void _onSnapshotUpdated(
    SkillsSnapshotUpdated event,
    Emitter<SkillsState> emit,
  ) {
    final skills = event.snapshot.skills;
    emit(state.copyWith(allSkills: skills, groups: _groupSkills(skills)));
  }

  void _onOpenCreateModal(
    SkillsOpenCreateModalRequested event,
    Emitter<SkillsState> emit,
  ) {
    emitEffect(
      SkillsShowFormModalEffect(suggestedCategories: state.availableCategories),
    );
  }

  void _onOpenEditModal(
    SkillsOpenEditModalRequested event,
    Emitter<SkillsState> emit,
  ) {
    emitEffect(
      SkillsShowFormModalEffect(
        initialSkill: event.skill,
        suggestedCategories: state.availableCategories,
      ),
    );
  }

  Future<void> _onSaved(SkillsSaved event, Emitter<SkillsState> emit) async {
    emit(state.copyWith(isUploading: true));
    try {
      final draft = event.skill;
      final uploadedMedia = await _mediaStorageRepository.uploadMediaItems(
        draft.media,
      );

      final normalizedCategory = draft.category.trim().isEmpty
          ? '기타'
          : draft.category.trim();
      final normalizedLinks = draft.links
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);

      final current = List<SkillItem>.from(state.allSkills);
      final isEdit = draft.id.isNotEmpty;

      if (isEdit) {
        final idx = current.indexWhere((s) => s.id == draft.id);
        final updated = draft.copyWith(
          category: normalizedCategory,
          name: draft.name.trim(),
          desc: draft.desc.trim(),
          links: normalizedLinks,
          media: uploadedMedia,
        );
        if (idx != -1) {
          current[idx] = updated.copyWith(checked: current[idx].checked);
        } else {
          current.add(updated);
        }
      } else {
        final created = SkillItem(
          id: _repository.newItemId(),
          category: normalizedCategory,
          name: draft.name.trim(),
          desc: draft.desc.trim(),
          checked: false,
          links: normalizedLinks,
          media: uploadedMedia,
        );
        current.add(created);
      }

      final savedId = isEdit ? draft.id : current.last.id;
      await _repository.upsertItem(current.firstWhere((s) => s.id == savedId));
      emit(
        state.copyWith(
          allSkills: List.unmodifiable(current),
          groups: _groupSkills(current),
          isUploading: false,
        ),
      );
      emitEffect(
        SkillsShowMessageEffect(
          isEdit ? '스킬 항목이 수정되었습니다.' : '새 스킬 항목이 추가되었습니다.',
        ),
      );
    } catch (e) {
      emit(state.copyWith(isUploading: false));
      emitEffect(
        SkillsShowMessageEffect('스킬 저장/업로드에 실패했습니다: $e', isError: true),
      );
    }
  }

  void _onDeleteRequested(
    SkillsDeleteRequested event,
    Emitter<SkillsState> emit,
  ) {
    // 본인 작성 항목만, 팀장·운영진은 모든 항목을 삭제할 수 있습니다 (설계 문서 6장).
    if (!_repository.currentSnapshot.canDelete(event.skill)) {
      emitEffect(
        const SkillsShowMessageEffect(
          TeamPermissions.deleteDeniedMessage,
          isError: true,
        ),
      );
      return;
    }
    emitEffect(SkillsConfirmDeleteEffect(event.skill));
  }

  Future<void> _onDeleteConfirmed(
    SkillsDeleteConfirmed event,
    Emitter<SkillsState> emit,
  ) async {
    emit(state.copyWith(isUploading: true));
    try {
      final next = state.allSkills
          .where((s) => s.id != event.skillId)
          .toList(growable: false);
      await _repository.deleteItem(TeamDataKey.skills, event.skillId);
      emit(
        state.copyWith(
          allSkills: next,
          groups: _groupSkills(next),
          isUploading: false,
        ),
      );
      emitEffect(const SkillsShowMessageEffect('스킬 항목이 삭제되었습니다.'));
    } catch (e) {
      emit(state.copyWith(isUploading: false));
      emitEffect(SkillsShowMessageEffect('스킬 삭제에 실패했습니다: $e', isError: true));
    }
  }

  void _onOpenLinkRequested(
    SkillsOpenLinkRequested event,
    Emitter<SkillsState> emit,
  ) {
    final uri = normalizeExternalLink(event.rawUrl);
    if (uri == null) {
      emitEffect(
        const SkillsShowMessageEffect('올바른 링크 주소가 아닙니다.', isError: true),
      );
      return;
    }
    emitEffect(SkillsOpenExternalUrlEffect(uri));
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
