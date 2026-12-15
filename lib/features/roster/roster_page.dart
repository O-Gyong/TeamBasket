import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/icf_badge.dart';
import 'package:team_basket/core/widgets/icf_card.dart';
import 'package:team_basket/core/widgets/media_preview_grid.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/roster/roster_bloc.dart';
import 'package:team_basket/features/roster/roster_effect.dart';
import 'package:team_basket/features/roster/roster_form_dialog.dart';
import 'package:team_basket/features/roster/roster_intent.dart';
import 'package:team_basket/features/roster/roster_state.dart';
import 'package:material_ui/material_ui.dart';

/// ICF 팀 로스터 탭 MVI 진입 페이지 (`index.html #roster` 1:1 포팅).
class RosterPage extends StatelessWidget {
  const RosterPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<RosterBloc>(
      create: (context) => RosterBloc(
        repository: context.read<TeamDataRepository>(),
        mediaStorageRepository: context.read<MediaStorageRepository>(),
      )..dispatch(const RosterStarted()),
      child: MviEffectListener<RosterBloc, RosterEffect>(
        onEffect: (context, effect) async {
          final bloc = context.read<RosterBloc>();
          final mediaRepo = context.read<MediaStorageRepository>();
          switch (effect) {
            case RosterShowFormModalEffect(:final initialPlayer):
              final saved = await RosterFormDialog.show(
                context,
                initialPlayer: initialPlayer,
                onPickImages: mediaRepo.pickImages,
              );
              if (saved != null && context.mounted) {
                bloc.dispatch(RosterPlayerSaved(saved));
              }
            case RosterConfirmDeleteEffect(:final player):
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('선수 삭제'),
                  content: Text("'${player.name}' 선수를 로스터에서 삭제하시겠습니까?"),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('취소'),
                    ),
                    FilledButton(
                      key: const Key('btn-confirm-delete-roster'),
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
                bloc.dispatch(RosterDeleteConfirmed(player.id));
              }
            case RosterShowMessageEffect(:final message, :final isError):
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
        child: const _RosterView(),
      ),
    );
  }
}

class _RosterView extends StatelessWidget {
  const _RosterView();

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return BlocBuilder<RosterBloc, RosterState>(
      builder: (context, state) {
        final bloc = context.read<RosterBloc>();

        return LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth;
            final lineupColumns = maxWidth >= 860
                ? 4
                : (maxWidth >= 460 ? 2 : 1);
            final rosterColumns = maxWidth >= 1080
                ? 4
                : (maxWidth >= 780 ? 3 : (maxWidth >= 320 ? 2 : 1));

            return SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _QuarterLineupsSection(
                    lineups: state.lineups,
                    columns: lineupColumns,
                  ),
                  const SizedBox(height: 20),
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
                            '팀 로스터 멤버 목록',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          IcfBadge(
                            label: '${state.players.length}명',
                            variant: IcfBadgeVariant.cyan,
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
                        key: const Key('btn-open-roster-modal'),
                        onPressed: state.isUploading
                            ? null
                            : () => bloc.dispatch(
                                const RosterOpenCreateModalRequested(),
                              ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('선수 등록'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (state.players.isEmpty)
                    IcfCard(
                      child: IcfEmptyState(
                        icon: Icons.groups_outlined,
                        message: '팀원이 등록되지 않았습니다.',
                        action: OutlinedButton.icon(
                          onPressed: () => bloc.dispatch(
                            const RosterOpenCreateModalRequested(),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('선수 등록'),
                        ),
                      ),
                    )
                  else
                    _ResponsiveWrapGrid(
                      columns: rosterColumns,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final player in state.players)
                          _RosterPlayerCard(
                            player: player,
                            compact: maxWidth < 460,
                            onEdit: () => bloc.dispatch(
                              RosterOpenEditModalRequested(player),
                            ),
                            onDelete: () =>
                                bloc.dispatch(RosterDeleteRequested(player)),
                          ),
                      ],
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _QuarterLineupsSection extends StatelessWidget {
  const _QuarterLineupsSection({required this.lineups, required this.columns});

  final List<LineupQuarter> lineups;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return IcfCard(
      key: const Key('quarter-lineups-card'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('쿼터별 스타팅', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            '각 쿼터별 출전 선수 명단입니다.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          if (lineups.isEmpty)
            const IcfEmptyState(
              icon: Icons.format_list_numbered_rounded,
              message: '등록된 쿼터별 라인업이 없습니다.',
            )
          else
            _ResponsiveWrapGrid(
              columns: columns,
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final lineup in lineups)
                  Container(
                    key: Key('lineup-${lineup.id}'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.bg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          lineup.quarter,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: c.primary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          lineup.players.trim().isEmpty
                              ? '미정'
                              : lineup.players.trim(),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: lineup.players.trim().isEmpty
                                    ? c.textMuted
                                    : c.textSecondary,
                                height: 1.45,
                              ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _RosterPlayerCard extends StatelessWidget {
  const _RosterPlayerCard({
    required this.player,
    required this.compact,
    required this.onEdit,
    required this.onDelete,
  });

  final RosterPlayer player;
  final bool compact;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    MediaItem? firstImage;
    for (final m in player.media) {
      if (!m.isVideo && (m.hasRemoteUrl || m.bytes != null)) {
        firstImage = m;
        break;
      }
    }

    final previewItems = player.media
        .map(
          (m) => MediaPreviewItem(
            url: m.hasRemoteUrl ? m.url : null,
            bytes: m.bytes,
            type: m.type,
            name: m.name,
          ),
        )
        .toList(growable: false);

    return IcfCard(
      key: Key('roster-card-${player.id}'),
      padding: EdgeInsets.all(compact ? 12 : 16),
      borderRadius: 18,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            right: 0,
            child: Text(
              '#${player.number}',
              style: TextStyle(
                fontSize: compact ? 14 : 17,
                fontWeight: FontWeight.w800,
                color: c.textSecondary,
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 6),
                _PlayerAvatar(firstImage: firstImage, size: compact ? 54 : 64),
                const SizedBox(height: 10),
                Text(
                  player.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                IcfBadge(
                  label: player.position.trim().isEmpty
                      ? '미지정'
                      : player.position.trim(),
                  variant: IcfBadgeVariant.accent,
                ),
                if (previewItems.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  MediaPreviewGrid(items: previewItems, itemSize: 40),
                ],
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _RosterActionButton(
                      buttonKey: Key('btn-edit-roster-${player.id}'),
                      tooltip: '선수 정보 수정',
                      icon: Icons.edit_outlined,
                      hoverColor: c.primary,
                      onTap: onEdit,
                    ),
                    const SizedBox(width: 8),
                    _RosterActionButton(
                      buttonKey: Key('btn-delete-roster-${player.id}'),
                      tooltip: '선수 삭제',
                      icon: Icons.delete_outline_rounded,
                      hoverColor: c.danger,
                      onTap: onDelete,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerAvatar extends StatelessWidget {
  const _PlayerAvatar({required this.firstImage, required this.size});

  final MediaItem? firstImage;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final imgItem = firstImage;

    if (imgItem == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c.surfaceHover,
          border: Border.all(color: c.borderStrong, width: 2),
        ),
        child: Center(
          child: Text('🏀', style: TextStyle(fontSize: size * 0.44)),
        ),
      );
    }

    final preview = MediaPreviewItem(
      url: imgItem.hasRemoteUrl ? imgItem.url : null,
      bytes: imgItem.bytes,
      type: imgItem.type,
      name: imgItem.name,
    );

    Widget imageWidget;
    if (imgItem.bytes != null) {
      imageWidget = Image.memory(imgItem.bytes!, fit: BoxFit.cover);
    } else {
      imageWidget = Image.network(
        imgItem.url!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Center(
          child: Icon(Icons.person_outline_rounded, color: c.textMuted),
        ),
      );
    }

    return GestureDetector(
      onTap: () => MediaLightboxDialog.show(context, preview),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: c.primary, width: 2),
        ),
        child: ClipOval(child: imageWidget),
      ),
    );
  }
}

class _RosterActionButton extends StatelessWidget {
  const _RosterActionButton({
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
        color: c.bg,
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

/// 동적 높이 카드를 깨짐 없이 다단 배치하는 반응형 그리드 헬퍼.
class _ResponsiveWrapGrid extends StatelessWidget {
  const _ResponsiveWrapGrid({
    required this.columns,
    required this.spacing,
    required this.runSpacing,
    required this.children,
  });

  final int columns;
  final double spacing;
  final double runSpacing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (columns <= 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1) SizedBox(height: runSpacing),
          ],
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: runSpacing,
          children: [
            for (final child in children)
              SizedBox(width: itemWidth, child: child),
          ],
        );
      },
    );
  }
}
