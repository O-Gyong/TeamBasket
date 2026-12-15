import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/icf_badge.dart';
import 'package:team_basket/core/widgets/icf_card.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/schedule/schedule_bloc.dart';
import 'package:team_basket/features/schedule/schedule_effect.dart';
import 'package:team_basket/features/schedule/schedule_form_dialog.dart';
import 'package:team_basket/features/schedule/schedule_intent.dart';
import 'package:team_basket/features/schedule/schedule_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 외부 URL 실행 콜백 (테스트 주입용).
typedef ExternalUrlLauncher = Future<void> Function(Uri uri);

/// ICF 대회 일정 탭 MVI 진입 페이지 (`index.html #schedule` 1:1 포팅).
class SchedulePage extends StatelessWidget {
  const SchedulePage({super.key, this.now, this.onLaunchUrl});

  final DateTime? now;
  final ExternalUrlLauncher? onLaunchUrl;

  Future<void> _defaultLaunchUrl(Uri uri) async {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ScheduleBloc>(
      create: (context) =>
          ScheduleBloc(repository: context.read<TeamDataRepository>(), now: now)
            ..dispatch(const ScheduleStarted()),
      child: MviEffectListener<ScheduleBloc, ScheduleEffect>(
        onEffect: (context, effect) async {
          final bloc = context.read<ScheduleBloc>();
          switch (effect) {
            case ScheduleShowFormModalEffect(:final initialGame):
              final saved = await ScheduleFormDialog.show(
                context,
                initialGame: initialGame,
                now: now,
              );
              if (saved != null && context.mounted) {
                bloc.dispatch(ScheduleGameSaved(saved));
              }
            case ScheduleConfirmDeleteEffect(:final game):
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('경기 일정 삭제'),
                  content: Text("'${game.opponent}' 경기 일정을 정말 삭제하시겠습니까?"),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('취소'),
                    ),
                    FilledButton(
                      key: const Key('btn-confirm-delete-schedule'),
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
                bloc.dispatch(ScheduleDeleteConfirmed(game.id));
              }
            case ScheduleOpenExternalUrlEffect(:final uri):
              final launcher = onLaunchUrl ?? _defaultLaunchUrl;
              await launcher(uri);
            case ScheduleShowMessageEffect(:final message, :final isError):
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
        child: const _ScheduleView(),
      ),
    );
  }
}

class _ScheduleView extends StatelessWidget {
  const _ScheduleView();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ScheduleBloc, ScheduleState>(
      builder: (context, state) {
        final bloc = context.read<ScheduleBloc>();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _FilterTabBar(
                  activeFilter: state.activeFilter,
                  onSelect: (filter) =>
                      bloc.dispatch(ScheduleFilterChanged(filter)),
                ),
                FilledButton.icon(
                  key: const Key('btn-open-schedule-modal'),
                  onPressed: state.isSaving
                      ? null
                      : () => bloc.dispatch(
                          const ScheduleOpenCreateModalRequested(),
                        ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('경기 등록'),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Expanded(
              child: state.filteredGames.isEmpty
                  ? SingleChildScrollView(
                      child: IcfCard(
                        child: IcfEmptyState(
                          icon: Icons.event_busy_outlined,
                          message: '조건에 맞는 경기 일정이 존재하지 않습니다.',
                          action: OutlinedButton.icon(
                            onPressed: () => bloc.dispatch(
                              const ScheduleOpenCreateModalRequested(),
                            ),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('새 경기 등록'),
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 16),
                      itemCount: state.filteredGames.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final game = state.filteredGames[index];
                        return _ScheduleGameCard(
                          game: game,
                          onOpenMap: () =>
                              bloc.dispatch(ScheduleOpenMapRequested(game)),
                          onEdit: () => bloc.dispatch(
                            ScheduleOpenEditModalRequested(game),
                          ),
                          onDelete: () =>
                              bloc.dispatch(ScheduleDeleteRequested(game)),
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

class _FilterTabBar extends StatelessWidget {
  const _FilterTabBar({required this.activeFilter, required this.onSelect});

  final ScheduleFilter activeFilter;
  final ValueChanged<ScheduleFilter> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.shadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final filter in ScheduleFilter.values)
            _FilterChipButton(
              key: Key('schedule-filter-${filter.name}'),
              label: filter.label,
              selected: filter == activeFilter,
              onTap: () => onSelect(filter),
            ),
        ],
      ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: selected ? c.primaryGradient : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ScheduleGameCard extends StatelessWidget {
  const _ScheduleGameCard({
    required this.game,
    required this.onOpenMap,
    required this.onEdit,
    required this.onDelete,
  });

  final ScheduleGame game;
  final VoidCallback onOpenMap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final parsedDate = parseScheduleDate(game.date);
    final monthStr = parsedDate != null ? '${parsedDate.month}월' : '-';
    final dayStr = parsedDate != null
        ? '${parsedDate.day}(${koreanWeekday(parsedDate)})'
        : game.date;

    final statusBadge = resolveGameStatusBadge(game);
    final badgeVariant = switch (statusBadge) {
      GameStatusBadge.win => IcfBadgeVariant.success,
      GameStatusBadge.lose => IcfBadgeVariant.danger,
      GameStatusBadge.draw => IcfBadgeVariant.cyan,
      GameStatusBadge.upcoming => IcfBadgeVariant.accent,
    };

    final location = parseGameLocation(game.location);
    final participants = parseParticipants(game.participants);
    final showScore =
        game.finished && game.ourScore != null && game.oppScore != null;

    final trailingActions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showScore) ...[
          Text(
            '${game.ourScore} : ${game.oppScore}',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800, color: c.textPrimary),
          ),
          const SizedBox(width: 8),
        ],
        IcfBadge(label: statusBadge.label, variant: badgeVariant),
        const SizedBox(width: 10),
        _ActionIconButton(
          buttonKey: Key('btn-edit-schedule-${game.id}'),
          tooltip: '수정',
          icon: Icons.edit_outlined,
          hoverColor: c.primary,
          onTap: onEdit,
        ),
        const SizedBox(width: 6),
        _ActionIconButton(
          buttonKey: Key('btn-delete-schedule-${game.id}'),
          tooltip: '삭제',
          icon: Icons.delete_outline_rounded,
          hoverColor: c.danger,
          onTap: onDelete,
        ),
      ],
    );

    final metaSection = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          constraints: const BoxConstraints(minWidth: 74),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: c.primaryLight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: c.primary.withValues(alpha: 0.22),
              width: 1.5,
            ),
          ),
          child: Column(
            children: [
              Text(
                monthStr,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: c.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                dayStr,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: c.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                game.opponent,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              if (!location.isEmpty) ...[
                const SizedBox(height: 6),
                Tooltip(
                  message: '네이버 지도로 보기',
                  child: InkWell(
                    key: Key('btn-map-schedule-${game.id}'),
                    onTap: onOpenMap,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.location_on_outlined,
                              size: 16,
                              color: c.primary,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  location.name,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.textPrimary,
                                        fontWeight: FontWeight.w500,
                                      ),
                                ),
                                if (location.hasAddress)
                                  Text(
                                    location.address,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(color: c.textSecondary),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (game.time.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.access_time_rounded,
                      size: 15,
                      color: c.textSecondary,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        game.time,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              if (participants.isNotEmpty)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.groups_outlined,
                        size: 16,
                        color: c.primary,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${participants.length}명 참가',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: c.primary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            participants.join(', '),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    Icon(Icons.groups_outlined, size: 16, color: c.textMuted),
                    const SizedBox(width: 5),
                    Text(
                      '참가자 미정',
                      style: TextStyle(fontSize: 12.5, color: c.textMuted),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );

    return IcfCard(
      key: Key('schedule-card-${game.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      borderRadius: 18,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 600) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: metaSection),
                const SizedBox(width: 14),
                trailingActions,
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              metaSection,
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.border)),
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: trailingActions,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ActionIconButton extends StatelessWidget {
  const _ActionIconButton({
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
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.borderStrong),
            ),
            child: Icon(icon, size: 17, color: c.textSecondary),
          ),
        ),
      ),
    );
  }
}
