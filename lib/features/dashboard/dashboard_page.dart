import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/layout/nav_tab.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/icf_badge.dart';
import 'package:team_basket/core/widgets/icf_card.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/dashboard/dashboard_bloc.dart';
import 'package:team_basket/features/dashboard/dashboard_effect.dart';
import 'package:team_basket/features/dashboard/dashboard_intent.dart';
import 'package:team_basket/features/dashboard/dashboard_state.dart';
import 'package:material_ui/material_ui.dart';

/// ICF 대시보드 탭 MVI 진입 페이지 (`BlocProvider` + `MviEffectListener` + 순수 선언형 뷰).
class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.onSelectTab,
    required this.onOpenTactic,
    this.now,
  });

  final ValueChanged<IcfTab> onSelectTab;
  final ValueChanged<String> onOpenTactic;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<DashboardBloc>(
      create: (context) =>
          DashboardBloc(repository: context.read<TeamDataRepository>(), now: now)
            ..dispatch(const DashboardStarted()),
      child: MviEffectListener<DashboardBloc, DashboardEffect>(
        onEffect: (_, effect) {
          switch (effect) {
            case DashboardNavigateToTabEffect(:final tab):
              onSelectTab(tab);
            case DashboardNavigateToTacticEffect(:final tacticId):
              onOpenTactic(tacticId);
          }
        },
        child: const _DashboardView(),
      ),
    );
  }
}

class _DashboardView extends StatelessWidget {
  const _DashboardView();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DashboardBloc, DashboardState>(
      builder: (context, state) {
        final bloc = context.read<DashboardBloc>();
        final summary = state.summary;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isWidePanels = constraints.maxWidth >= 780;
            final isSideBySideStats = constraints.maxWidth >= 520;

            return SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _HeroBannerCard(
                    summary: summary,
                    isRemoteConnected: state.isRemoteConnected,
                    onOpenTactics: () => bloc.dispatch(
                      const DashboardOpenTabRequested(IcfTab.tactics),
                    ),
                    onOpenSchedule: () => bloc.dispatch(
                      const DashboardOpenTabRequested(IcfTab.schedule),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _StatsSection(
                    summary: summary,
                    sideBySide: isSideBySideStats,
                    onTapSchedule: () => bloc.dispatch(
                      const DashboardOpenTabRequested(IcfTab.schedule),
                    ),
                    onTapRoster: () => bloc.dispatch(
                      const DashboardOpenTabRequested(IcfTab.roster),
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (isWidePanels)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 12,
                          child: _UpcomingGamesPanel(
                            games: summary.upcomingTop3,
                            now: state.referenceNow,
                            onViewAll: () => bloc.dispatch(
                              const DashboardOpenTabRequested(IcfTab.schedule),
                            ),
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          flex: 8,
                          child: _RecentTacticsPanel(
                            tactics: summary.recentTacticsTop3,
                            onViewAll: () => bloc.dispatch(
                              const DashboardOpenTabRequested(IcfTab.tactics),
                            ),
                            onOpenTactic: (id) =>
                                bloc.dispatch(DashboardOpenTacticRequested(id)),
                          ),
                        ),
                      ],
                    )
                  else ...[
                    _UpcomingGamesPanel(
                      games: summary.upcomingTop3,
                      now: state.referenceNow,
                      onViewAll: () => bloc.dispatch(
                        const DashboardOpenTabRequested(IcfTab.schedule),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _RecentTacticsPanel(
                      tactics: summary.recentTacticsTop3,
                      onViewAll: () => bloc.dispatch(
                        const DashboardOpenTabRequested(IcfTab.tactics),
                      ),
                      onOpenTactic: (id) =>
                          bloc.dispatch(DashboardOpenTacticRequested(id)),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _HeroBannerCard extends StatelessWidget {
  const _HeroBannerCard({
    required this.summary,
    required this.isRemoteConnected,
    required this.onOpenTactics,
    required this.onOpenSchedule,
  });

  final DashboardSummary summary;
  final bool isRemoteConnected;
  final VoidCallback onOpenTactics;
  final VoidCallback onOpenSchedule;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final baseStyle = Theme.of(context).textTheme.headlineMedium
        ?.copyWith(height: 1.32, letterSpacing: -0.5);
    final highlightStyle = baseStyle?.copyWith(color: c.primary);

    return IcfCard(
      key: const Key('dashboard-hero-card'),
      padding: const EdgeInsets.all(24),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [c.heroGradientStart, c.heroGradientEnd],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const IcfBadge(
                label: 'D-Day 카운트다운',
                variant: IcfBadgeVariant.accent,
              ),
              IcfBadge(
                label: isRemoteConnected ? '실시간 동기화' : '로컬 캐시',
                variant: isRemoteConnected
                    ? IcfBadgeVariant.success
                    : IcfBadgeVariant.neutral,
                icon: isRemoteConnected
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_off_outlined,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text.rich(
            _buildHeroTitleSpan(baseStyle, highlightStyle),
            key: const Key('dashboard-hero-title'),
          ),
          const SizedBox(height: 8),
          Text(
            summary.heroSubtitle,
            key: const Key('dashboard-hero-subtitle'),
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              FilledButton(
                key: const Key('btn-hero-tactics'),
                onPressed: onOpenTactics,
                child: const Text('전술 확인하기'),
              ),
              OutlinedButton(
                key: const Key('btn-hero-schedule'),
                onPressed: onOpenSchedule,
                child: const Text('일정 등록하기'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  TextSpan _buildHeroTitleSpan(TextStyle? base, TextStyle? highlight) {
    final game = summary.nextGame;
    final diff = summary.nextGameDiffDays;

    if (game == null || diff == null) {
      return TextSpan(
        style: base,
        children: [
          const TextSpan(text: '등록된 다가오는 '),
          TextSpan(text: '경기 일정이 없습니다.', style: highlight),
        ],
      );
    }

    if (diff <= 0) {
      return TextSpan(
        style: base,
        children: [
          const TextSpan(text: '오늘 바로 '),
          TextSpan(text: game.opponent, style: highlight),
          const TextSpan(text: ' 경기가 '),
          TextSpan(text: 'D-Day', style: highlight),
          const TextSpan(text: '!'),
        ],
      );
    }

    return TextSpan(
      style: base,
      children: [
        const TextSpan(text: '다음 경기 '),
        TextSpan(text: game.opponent, style: highlight),
        const TextSpan(text: '까지 '),
        TextSpan(text: 'D-$diff', style: highlight),
        const TextSpan(text: ' 남았습니다!'),
      ],
    );
  }
}

class _StatsSection extends StatelessWidget {
  const _StatsSection({
    required this.summary,
    required this.sideBySide,
    required this.onTapSchedule,
    required this.onTapRoster,
  });

  final DashboardSummary summary;
  final bool sideBySide;
  final VoidCallback onTapSchedule;
  final VoidCallback onTapRoster;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    final upcomingCard = _StatCard(
      cardKey: const Key('stat-upcoming-card'),
      icon: Icons.calendar_today_rounded,
      iconBg: c.primaryLight,
      iconColor: c.primary,
      label: '남은 경기',
      value: '${summary.upcomingCount}',
      desc: '총 ${summary.totalGamesCount}개 경기 일정',
      onTap: onTapSchedule,
    );

    final rosterCard = _StatCard(
      cardKey: const Key('stat-roster-card'),
      icon: Icons.person_outline_rounded,
      iconBg: c.secondaryLight,
      iconColor: c.secondary,
      label: '등록 선수',
      value: '${summary.rosterCount}',
      desc: '로스터 멤버 전체 수',
      onTap: onTapRoster,
    );

    if (sideBySide) {
      return Row(
        children: [
          Expanded(child: upcomingCard),
          const SizedBox(width: 18),
          Expanded(child: rosterCard),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [upcomingCard, const SizedBox(height: 14), rosterCard],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.cardKey,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.desc,
    required this.onTap,
  });

  final Key cardKey;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String value;
  final String desc;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return IcfCard(
      key: cardKey,
      padding: const EdgeInsets.all(20),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(icon, size: 27, color: iconColor),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(context).textTheme.headlineLarge
                      ?.copyWith(fontSize: 30, height: 1.15),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingGamesPanel extends StatelessWidget {
  const _UpcomingGamesPanel({
    required this.games,
    required this.now,
    required this.onViewAll,
  });

  final List<ScheduleGame> games;
  final DateTime now;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return IcfCard(
      key: const Key('dashboard-schedule-panel'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelHeader(
            title: '다가오는 경기 일정',
            actionLabel: '전체보기 →',
            onAction: onViewAll,
          ),
          const SizedBox(height: 14),
          if (games.isEmpty)
            IcfEmptyState(
              icon: Icons.event_busy_outlined,
              message: '예정된 경기가 없습니다.',
              action: OutlinedButton(
                onPressed: onViewAll,
                child: const Text('경기 등록하러 가기'),
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < games.length; i++) ...[
                  _UpcomingGameRow(
                    game: games[i],
                    now: now,
                    borderColor: c.border,
                    onTap: onViewAll,
                  ),
                  if (i < games.length - 1) const SizedBox(height: 10),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _UpcomingGameRow extends StatelessWidget {
  const _UpcomingGameRow({
    required this.game,
    required this.now,
    required this.borderColor,
    required this.onTap,
  });

  final ScheduleGame game;
  final DateTime now;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final parsed = parseScheduleDate(game.date);
    final diff = daysUntilGame(game, now) ?? 0;

    final monthText = parsed != null ? '${parsed.month}월' : '-';
    final dayText = parsed != null
        ? '${parsed.day}(${koreanWeekday(parsed)})'
        : game.date;

    final venueParts = <String>[
      if (game.location.trim().isNotEmpty) '🏀 ${game.location.trim()}',
      if (game.time.trim().isNotEmpty) '⏰ ${game.time.trim()}',
    ];

    return Material(
      color: c.bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    constraints: const BoxConstraints(minWidth: 64),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: c.primaryLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: c.primary.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          monthText,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: c.primary,
                          ),
                        ),
                        Text(
                          dayText,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  IcfBadge(
                    label: formatDDayLabel(diff),
                    variant: IcfBadgeVariant.accent,
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      game.opponent,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (venueParts.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        venueParts.join(' | '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentTacticsPanel extends StatelessWidget {
  const _RecentTacticsPanel({
    required this.tactics,
    required this.onViewAll,
    required this.onOpenTactic,
  });

  final List<TacticItem> tactics;
  final VoidCallback onViewAll;
  final ValueChanged<String> onOpenTactic;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return IcfCard(
      key: const Key('dashboard-tactics-panel'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelHeader(
            title: '최근 등록된 전술',
            actionLabel: '전체보기 →',
            onAction: onViewAll,
          ),
          const SizedBox(height: 14),
          if (tactics.isEmpty)
            IcfEmptyState(
              icon: Icons.sports_basketball_outlined,
              message: '등록된 전술이 없습니다.',
              action: OutlinedButton(
                onPressed: onViewAll,
                child: const Text('전술보드 짜기'),
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < tactics.length; i++) ...[
                  Material(
                    color: c.bg,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      key: Key('dashboard-tactic-${tactics[i].id}'),
                      onTap: () => onOpenTactic(tactics[i].id),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: c.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tactics[i].title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontSize: 14.5),
                                  ),
                                  if (tactics[i].desc.trim().isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      tactics[i].desc.trim(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '전술보드 →',
                              style: TextStyle(
                                color: c.primary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (i < tactics.length - 1) const SizedBox(height: 10),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return Container(
      padding: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}
