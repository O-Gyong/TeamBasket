import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/icf_badge.dart';
import 'package:team_basket/core/widgets/icf_card.dart';
import 'package:team_basket/core/widgets/media_preview_grid.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/skills/skill_form_dialog.dart';
import 'package:team_basket/features/skills/skills_bloc.dart';
import 'package:team_basket/features/skills/skills_effect.dart';
import 'package:team_basket/features/skills/skills_intent.dart';
import 'package:team_basket/features/skills/skills_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 외부 링크 실행 콜백 (테스트 주입용).
typedef SkillUrlLauncher = Future<void> Function(Uri uri);

/// ICF 스킬 탭 MVI 진입 페이지 (`index.html #skills` 1:1 포팅).
class SkillsPage extends StatelessWidget {
  const SkillsPage({super.key, this.onLaunchUrl});

  final SkillUrlLauncher? onLaunchUrl;

  Future<void> _defaultLaunchUrl(Uri uri) async {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<SkillsBloc>(
      create: (context) => SkillsBloc(
        repository: context.read<TeamDataRepository>(),
        mediaStorageRepository: context.read<MediaStorageRepository>(),
      )..dispatch(const SkillsStarted()),
      child: MviEffectListener<SkillsBloc, SkillsEffect>(
        onEffect: (context, effect) async {
          final bloc = context.read<SkillsBloc>();
          final mediaRepo = context.read<MediaStorageRepository>();
          switch (effect) {
            case SkillsShowFormModalEffect(
              :final initialSkill,
              :final suggestedCategories,
            ):
              final saved = await SkillFormDialog.show(
                context,
                initialSkill: initialSkill,
                suggestedCategories: suggestedCategories,
                onPickImages: mediaRepo.pickImages,
              );
              if (saved != null && context.mounted) {
                bloc.dispatch(SkillsSaved(saved));
              }
            case SkillsConfirmDeleteEffect(:final skill):
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('스킬 항목 삭제'),
                  content: Text("'${skill.name}' 스킬 항목을 삭제하시겠습니까?"),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('취소'),
                    ),
                    FilledButton(
                      key: const Key('btn-confirm-delete-skill'),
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
                bloc.dispatch(SkillsDeleteConfirmed(skill.id));
              }
            case SkillsOpenExternalUrlEffect(:final uri):
              final launcher = onLaunchUrl ?? _defaultLaunchUrl;
              await launcher(uri);
            case SkillsShowMessageEffect(:final message, :final isError):
              final c = context.icfColors;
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
        child: const _SkillsView(),
      ),
    );
  }
}

class _SkillsView extends StatelessWidget {
  const _SkillsView();

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return BlocBuilder<SkillsBloc, SkillsState>(
      builder: (context, state) {
        final bloc = context.read<SkillsBloc>();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '스킬 체크리스트',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    IcfBadge(
                      label: '${state.allSkills.length}개 항목',
                      variant: IcfBadgeVariant.accent,
                    ),
                    if (state.isUploading)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: c.primary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '업로드 중...',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: c.primary,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                FilledButton.icon(
                  key: const Key('btn-open-skill-modal'),
                  onPressed: state.isUploading
                      ? null
                      : () => bloc.dispatch(
                          const SkillsOpenCreateModalRequested(),
                        ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('스킬 추가'),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Expanded(
              child: state.groups.isEmpty
                  ? SingleChildScrollView(
                      child: IcfCard(
                        child: IcfEmptyState(
                          icon: Icons.check_circle_outline_rounded,
                          message: '등록된 스킬이 없습니다.',
                          action: OutlinedButton.icon(
                            onPressed: () => bloc.dispatch(
                              const SkillsOpenCreateModalRequested(),
                            ),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('스킬 추가'),
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 16),
                      itemCount: state.groups.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (context, index) {
                        final group = state.groups[index];
                        return _SkillCategoryCard(
                          group: group,
                          onEdit: (skill) => bloc.dispatch(
                            SkillsOpenEditModalRequested(skill),
                          ),
                          onDelete: (skill) =>
                              bloc.dispatch(SkillsDeleteRequested(skill)),
                          onOpenLink: (url) =>
                              bloc.dispatch(SkillsOpenLinkRequested(url)),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _SkillCategoryCard extends StatelessWidget {
  const _SkillCategoryCard({
    required this.group,
    required this.onEdit,
    required this.onDelete,
    required this.onOpenLink,
  });

  final SkillCategoryGroup group;
  final ValueChanged<SkillItem> onEdit;
  final ValueChanged<SkillItem> onDelete;
  final ValueChanged<String> onOpenLink;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return IcfCard(
      key: Key('skill-category-${group.category}'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '🏀 ${group.category}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IcfBadge(
                  label: '${group.items.length}',
                  variant: IcfBadgeVariant.neutral,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < group.items.length; i++) ...[
            _SkillItemTile(
              skill: group.items[i],
              onEdit: () => onEdit(group.items[i]),
              onDelete: () => onDelete(group.items[i]),
              onOpenLink: onOpenLink,
            ),
            if (i < group.items.length - 1) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _SkillItemTile extends StatelessWidget {
  const _SkillItemTile({
    required this.skill,
    required this.onEdit,
    required this.onDelete,
    required this.onOpenLink,
  });

  final SkillItem skill;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<String> onOpenLink;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return Container(
      key: Key('skill-item-${skill.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      skill.name,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (skill.desc.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        skill.desc.trim(),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _SkillActionButton(
                buttonKey: Key('btn-edit-skill-${skill.id}'),
                tooltip: '항목 수정',
                icon: Icons.edit_outlined,
                hoverColor: c.primary,
                onTap: onEdit,
              ),
              const SizedBox(width: 6),
              _SkillActionButton(
                buttonKey: Key('btn-delete-skill-${skill.id}'),
                tooltip: '항목 삭제',
                icon: Icons.delete_outline_rounded,
                hoverColor: c.danger,
                onTap: onDelete,
              ),
            ],
          ),
          if (skill.links.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (var i = 0; i < skill.links.length; i++) ...[
              _SkillLinkButton(
                url: skill.links[i],
                onTap: () => onOpenLink(skill.links[i]),
              ),
              if (i < skill.links.length - 1) const SizedBox(height: 6),
            ],
          ],
          if (skill.media.isNotEmpty) ...[
            const SizedBox(height: 10),
            MediaPreviewGrid(
              items: skill.media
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
        ],
      ),
    );
  }
}

class _SkillLinkButton extends StatelessWidget {
  const _SkillLinkButton({required this.url, required this.onTap});

  final String url;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return Tooltip(
      message: url,
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.borderStrong, width: 1.2),
            ),
            child: Row(
              children: [
                Icon(Icons.link_rounded, size: 16, color: c.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    url,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: c.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.open_in_new_rounded, size: 14, color: c.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SkillActionButton extends StatelessWidget {
  const _SkillActionButton({
    required this.buttonKey,
    required this.tooltip,
    required this.icon,
    required this.hoverColor,
    required this.onTap,
  });

  final Key buttonKey;
  final String tooltip;
  final IconData icon;
  final Color hoverColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: buttonKey,
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          hoverColor: hoverColor.withValues(alpha: 0.12),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.borderStrong),
            ),
            child: Icon(icon, size: 16, color: c.textSecondary),
          ),
        ),
      ),
    );
  }
}
