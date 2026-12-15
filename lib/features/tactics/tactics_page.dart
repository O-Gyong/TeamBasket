import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/icf_badge.dart';
import 'package:team_basket/core/widgets/icf_card.dart';
import 'package:team_basket/core/widgets/link_input_list.dart';
import 'package:team_basket/core/widgets/media_preview_grid.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/tactics/tactics_bloc.dart';
import 'package:team_basket/features/tactics/tactics_effect.dart';
import 'package:team_basket/features/tactics/tactics_intent.dart';
import 'package:team_basket/features/tactics/tactics_state.dart';
import 'package:team_basket/features/tactics/widgets/tactics_board_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 외부 링크 실행 콜백 (테스트 주입용).
typedef TacticUrlLauncher = Future<void> Function(Uri uri);

/// ICF 인터랙티브 전술보드 탭 MVI 진입 페이지 (`index.html #tactics` 1:1 포팅).
class TacticsPage extends StatelessWidget {
  const TacticsPage({super.key, this.initialTacticId, this.onLaunchUrl});

  final String? initialTacticId;
  final TacticUrlLauncher? onLaunchUrl;

  Future<void> _defaultLaunchUrl(Uri uri) async {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<TacticsBloc>(
      create: (context) => TacticsBloc(
        repository: context.read<TeamDataRepository>(),
        mediaStorageRepository: context.read<MediaStorageRepository>(),
      )..dispatch(TacticsStarted(initialTacticId: initialTacticId)),
      child: _TacticsView(
        initialTacticId: initialTacticId,
        onLaunchUrl: onLaunchUrl ?? _defaultLaunchUrl,
      ),
    );
  }
}

class _TacticsView extends StatefulWidget {
  const _TacticsView({
    required this.initialTacticId,
    required this.onLaunchUrl,
  });

  final String? initialTacticId;
  final TacticUrlLauncher onLaunchUrl;

  @override
  State<_TacticsView> createState() => _TacticsViewState();
}

class _TacticsViewState extends State<_TacticsView> {
  final _scrollController = ScrollController();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();

  List<String> _formLinks = const [];
  int _syncedRevision = -1;
  bool _isBoardInteracting = false;
  bool _isPickingMedia = false;

  @override
  void didUpdateWidget(covariant _TacticsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTacticId != null &&
        widget.initialTacticId != oldWidget.initialTacticId) {
      context.read<TacticsBloc>().dispatch(
        TacticsSelectTacticRequested(widget.initialTacticId!),
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _syncFormControllersIfNeeded(TacticsState state) {
    if (_syncedRevision == state.formRevision) return;
    _syncedRevision = state.formRevision;
    _titleController.text = state.formTitle;
    _descController.text = state.formDesc;
    _formLinks = List<String>.from(state.formLinks);
  }

  Future<void> _pickMedia(TacticsBloc bloc) async {
    if (_isPickingMedia) return;
    setState(() => _isPickingMedia = true);
    try {
      final picked = await context.read<MediaStorageRepository>().pickImages();
      if (!mounted) return;
      if (picked.isNotEmpty) {
        bloc.dispatch(TacticsFormMediaAdded(picked));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('사진을 불러오는 중 오류가 발생했습니다: $e')));
    } finally {
      if (mounted) {
        setState(() => _isPickingMedia = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return MviEffectListener<TacticsBloc, TacticsEffect>(
      onEffect: (context, effect) async {
        final bloc = context.read<TacticsBloc>();
        switch (effect) {
          case TacticsConfirmDeleteEffect(:final tactic):
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('전술 삭제'),
                content: Text("'${tactic.title}' 전술을 정말 삭제하시겠습니까?"),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text('취소'),
                  ),
                  FilledButton(
                    key: const Key('btn-confirm-delete-tactic'),
                    style: FilledButton.styleFrom(
                      backgroundColor: dialogContext.icfColors.danger,
                    ),
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text('삭제'),
                  ),
                ],
              ),
            );
            if (confirmed == true && context.mounted) {
              bloc.dispatch(TacticsDeleteConfirmed(tactic.id));
            }
          case TacticsOpenExternalUrlEffect(:final uri):
            await widget.onLaunchUrl(uri);
          case TacticsShowMessageEffect(:final message, :final isError):
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(message),
                  backgroundColor: isError ? c.danger : null,
                ),
              );
        }
      },
      child: BlocBuilder<TacticsBloc, TacticsState>(
        builder: (context, state) {
          _syncFormControllersIfNeeded(state);
          final bloc = context.read<TacticsBloc>();
          final selectedTactic = state.selectedTactic;

          return SingleChildScrollView(
            controller: _scrollController,
            physics: _isBoardInteracting
                ? const NeverScrollableScrollPhysics()
                : null,
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (selectedTactic != null) ...[
                  _SelectedTacticNotesCard(
                    tactic: selectedTactic,
                    onOpenLink: (url) =>
                        bloc.dispatch(TacticsOpenLinkRequested(url)),
                  ),
                  const SizedBox(height: 16),
                ],
                IcfCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        key: const Key('btn-toggle-board-collapse'),
                        onTap: () =>
                            bloc.dispatch(const TacticsBoardCollapseToggled()),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '🏀 전술 보드',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ),
                              IcfBadge(
                                label: state.isBoardCollapsed ? '펼치기' : '접기',
                                variant: state.isBoardCollapsed
                                    ? IcfBadgeVariant.accent
                                    : IcfBadgeVariant.neutral,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!state.isBoardCollapsed) ...[
                        const SizedBox(height: 12),
                        TacticsBoardWidget(
                          state: state,
                          onToggleFullscreen: () =>
                              TacticsFullscreenDialog.show(context, bloc),
                          onInteractingChanged: (interacting) {
                            if (_isBoardInteracting != interacting) {
                              setState(() => _isBoardInteracting = interacting);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                if (selectedTactic != null &&
                    selectedTactic.media.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  IcfCard(
                    key: const Key('tactic-board-media-container'),
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '📺 참고 (${selectedTactic.title})',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        MediaPreviewGrid(
                          itemSize: 120,
                          items: selectedTactic.media
                              .map(
                                (m) => MediaPreviewItem(
                                  url: m.hasRemoteUrl ? m.url : null,
                                  bytes: m.bytes,
                                  type: m.type,
                                  name: m.name,
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                IcfCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '전술 목록',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              IcfBadge(
                                label: '${state.tactics.length}건',
                                variant: IcfBadgeVariant.accent,
                              ),
                            ],
                          ),
                          if (!state.isFormVisible)
                            FilledButton.icon(
                              key: const Key('btn-show-tactic-form'),
                              onPressed: () => bloc.dispatch(
                                const TacticsShowCreateFormRequested(),
                              ),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('전술 추가'),
                            ),
                        ],
                      ),
                      if (state.isFormVisible) ...[
                        const SizedBox(height: 14),
                        _TacticFormPanel(
                          state: state,
                          titleController: _titleController,
                          descController: _descController,
                          initialLinks: _formLinks,
                          isPickingMedia: _isPickingMedia,
                          onLinksChanged: (links) => _formLinks = links,
                          onPickMedia: () => _pickMedia(bloc),
                          onRemoveMedia: (idx) =>
                              bloc.dispatch(TacticsFormMediaRemoved(idx)),
                          onSave: () => bloc.dispatch(
                            TacticsSaveRequested(
                              title: _titleController.text,
                              desc: _descController.text,
                              links: _formLinks,
                            ),
                          ),
                          onCancelSelection: () => bloc.dispatch(
                            const TacticsCancelSelectionRequested(),
                          ),
                          onHideForm: () =>
                              bloc.dispatch(const TacticsHideFormRequested()),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Divider(color: c.border, height: 1),
                      const SizedBox(height: 14),
                      if (state.tactics.isEmpty)
                        const IcfEmptyState(
                          icon: Icons.sports_basketball_outlined,
                          message: '등록된 전술이 없습니다.',
                        )
                      else
                        Column(
                          children: [
                            for (var i = 0; i < state.tactics.length; i++) ...[
                              _SavedTacticTile(
                                tactic: state.tactics[i],
                                isSelected:
                                    state.tactics[i].id ==
                                    state.selectedTacticId,
                                onSelect: () {
                                  bloc.dispatch(
                                    TacticsSelectTacticRequested(
                                      state.tactics[i].id,
                                    ),
                                  );
                                  if (_scrollController.hasClients) {
                                    _scrollController.animateTo(
                                      0,
                                      duration: const Duration(
                                        milliseconds: 250,
                                      ),
                                      curve: Curves.easeOut,
                                    );
                                  }
                                },
                                onDelete: () => bloc.dispatch(
                                  TacticsDeleteRequested(state.tactics[i]),
                                ),
                              ),
                              if (i < state.tactics.length - 1)
                                const SizedBox(height: 10),
                            ],
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SelectedTacticNotesCard extends StatelessWidget {
  const _SelectedTacticNotesCard({
    required this.tactic,
    required this.onOpenLink,
  });

  final TacticItem tactic;
  final ValueChanged<String> onOpenLink;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final hasDesc = tactic.desc.trim().isNotEmpty;

    return IcfCard(
      key: const Key('tactic-board-notes-container'),
      leftAccentColor: c.primary,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '📋 작전 노트',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: c.primary,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(tactic.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            hasDesc ? tactic.desc.trim() : '작성된 작전 설명이 없습니다.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: hasDesc ? c.textPrimary : c.textMuted,
              fontStyle: hasDesc ? FontStyle.normal : FontStyle.italic,
              height: 1.55,
            ),
          ),
          if (tactic.links.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final link in tactic.links)
                  ActionChip(
                    avatar: Icon(
                      Icons.link_rounded,
                      size: 15,
                      color: c.primary,
                    ),
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 240),
                      child: Text(
                        link,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    onPressed: () => onOpenLink(link),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TacticFormPanel extends StatelessWidget {
  const _TacticFormPanel({
    required this.state,
    required this.titleController,
    required this.descController,
    required this.initialLinks,
    required this.isPickingMedia,
    required this.onLinksChanged,
    required this.onPickMedia,
    required this.onRemoveMedia,
    required this.onSave,
    required this.onCancelSelection,
    required this.onHideForm,
  });

  final TacticsState state;
  final TextEditingController titleController;
  final TextEditingController descController;
  final List<String> initialLinks;
  final bool isPickingMedia;
  final ValueChanged<List<String>> onLinksChanged;
  final VoidCallback onPickMedia;
  final ValueChanged<int> onRemoveMedia;
  final VoidCallback onSave;
  final VoidCallback onCancelSelection;
  final VoidCallback onHideForm;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final isEditing = state.selectedTacticId != null;

    return Container(
      key: const Key('tactic-input-form'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.borderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isEditing ? '선택된 전술 수정' : '전술 정보 입력',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('field-tactic-title'),
            controller: titleController,
            decoration: const InputDecoration(
              labelText: '전술 이름 *',
              hintText: '예: 2-3 지역방어 돌파 작전',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('field-tactic-desc'),
            controller: descController,
            minLines: 3,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: '설명 및 지시사항',
              hintText: '작전 내용과 선수들의 움직임을 기록하세요...',
            ),
          ),
          const SizedBox(height: 14),
          LinkInputList(
            key: ValueKey('tactic-links-${state.formRevision}'),
            initialLinks: initialLinks,
            label: '참고 링크 (유튜브 등)',
            hintText: '예: https://youtube.com/watch?v=...',
            onChanged: onLinksChanged,
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const Key('btn-pick-tactic-media'),
            onPressed: isPickingMedia ? null : onPickMedia,
            icon: isPickingMedia
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: c.primary,
                    ),
                  )
                : const Icon(Icons.add_photo_alternate_outlined, size: 18),
            label: Text(isPickingMedia ? '사진 불러오는 중...' : '사진 첨부'),
          ),
          if (state.formMedia.isNotEmpty) ...[
            const SizedBox(height: 10),
            MediaPreviewGrid(
              items: state.formMedia
                  .map(
                    (m) => MediaPreviewItem(
                      url: m.hasRemoteUrl ? m.url : null,
                      bytes: m.bytes,
                      type: m.type,
                      name: m.name,
                    ),
                  )
                  .toList(growable: false),
              onRemove: onRemoveMedia,
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const Key('btn-save-tactic'),
                onPressed: state.isUploading ? null : onSave,
                child: Text(
                  state.isUploading
                      ? '업로드 중...'
                      : (isEditing ? '전술 업데이트' : '전술 저장'),
                ),
              ),
              if (isEditing)
                OutlinedButton(
                  key: const Key('btn-cancel-tactic-edit'),
                  onPressed: onCancelSelection,
                  child: const Text('선택 해제'),
                ),
              OutlinedButton(
                key: const Key('btn-hide-tactic-form'),
                onPressed: onHideForm,
                child: const Text('닫기'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SavedTacticTile extends StatelessWidget {
  const _SavedTacticTile({
    required this.tactic,
    required this.isSelected,
    required this.onSelect,
    required this.onDelete,
  });

  final TacticItem tactic;
  final bool isSelected;
  final VoidCallback onSelect;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return Material(
      color: isSelected ? c.primaryLight : c.bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: Key('saved-tactic-${tactic.id}'),
        onTap: onSelect,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? c.primary : c.border,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          tactic.title,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (isSelected)
                          const IcfBadge(
                            label: '선택됨',
                            variant: IcfBadgeVariant.accent,
                          ),
                        IcfBadge(
                          label: tactic.courtView == 'full' ? '풀코트' : '하프코트',
                          variant: IcfBadgeVariant.neutral,
                        ),
                      ],
                    ),
                    if (tactic.desc.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        tactic.desc.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                key: Key('btn-delete-tactic-${tactic.id}'),
                tooltip: '삭제',
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
