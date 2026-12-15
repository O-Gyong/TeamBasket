import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/layout/nav_tab.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/icf_badge.dart';
import 'package:team_basket/core/widgets/icf_card.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/more/more_bloc.dart';
import 'package:team_basket/features/more/more_effect.dart';
import 'package:team_basket/features/more/more_intent.dart';
import 'package:team_basket/features/more/more_state.dart';
import 'package:material_ui/material_ui.dart';

/// ICF 모바일 '더보기' 허브 페이지 (스킬 · 경기 규칙 · 앱 설정).
class MorePage extends StatelessWidget {
  const MorePage({
    super.key,
    required this.onSelectTab,
    required this.isDark,
    required this.onToggleTheme,
    this.teamSection,
    this.accountSection,
  });

  final ValueChanged<IcfTab> onSelectTab;
  final bool isDark;
  final VoidCallback onToggleTheme;

  /// 상단 '팀' 섹션 위젯 (팀 관리 진입, 로그인 사용 시 주입). `null`이면 섹션을 숨깁니다.
  final Widget? teamSection;

  /// 상단 '계정' 섹션 위젯 (로그인 사용 시 주입). `null`이면 섹션을 숨깁니다.
  final Widget? accountSection;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<MoreBloc>(
      create: (context) =>
          MoreBloc(repository: context.read<TeamDataRepository>())
            ..dispatch(const MoreStarted()),
      child: MviEffectListener<MoreBloc, MoreEffect>(
        onEffect: (_, effect) {
          switch (effect) {
            case MoreNavigateToTabEffect(:final tab):
              onSelectTab(tab);
          }
        },
        child: _MoreView(
          isDark: isDark,
          onToggleTheme: onToggleTheme,
          teamSection: teamSection,
          accountSection: accountSection,
        ),
      ),
    );
  }
}

class _MoreView extends StatelessWidget {
  const _MoreView({
    required this.isDark,
    required this.onToggleTheme,
    this.teamSection,
    this.accountSection,
  });

  final bool isDark;
  final VoidCallback onToggleTheme;
  final Widget? teamSection;
  final Widget? accountSection;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return BlocBuilder<MoreBloc, MoreState>(
      builder: (context, state) {
        final bloc = context.read<MoreBloc>();

        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (teamSection != null) ...[
                    _SectionLabel(title: '팀'),
                    const SizedBox(height: 10),
                    teamSection!,
                    const SizedBox(height: 24),
                  ],
                  if (accountSection != null) ...[
                    _SectionLabel(title: '계정'),
                    const SizedBox(height: 10),
                    accountSection!,
                    const SizedBox(height: 24),
                  ],
                  _SectionLabel(title: '훈련 & 규정'),
                  const SizedBox(height: 10),
                  IcfCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _MoreMenuTile(
                          tileKey: const Key('more-menu-skills'),
                          icon: IcfTab.skills.activeIcon,
                          iconColor: c.primary,
                          iconBg: c.primaryLight,
                          title: '스킬 체크리스트',
                          subtitle: state.totalSkills == 0
                              ? '등록된 농구 스킬 훈련 항목 보기'
                              : '${state.completedSkills} / ${state.totalSkills} 항목 완료 (${state.skillCompletionPercent}%)',
                          trailing: state.totalSkills > 0
                              ? IcfBadge(
                                  label: '${state.skillCompletionPercent}%',
                                  variant: state.skillCompletionPercent == 100
                                      ? IcfBadgeVariant.success
                                      : IcfBadgeVariant.accent,
                                )
                              : null,
                          onTap: () => bloc.dispatch(
                            const MoreOpenTabRequested(IcfTab.skills),
                          ),
                        ),
                        Divider(height: 1, thickness: 1, color: c.border),
                        _MoreMenuTile(
                          tileKey: const Key('more-menu-rules'),
                          icon: IcfTab.rules.activeIcon,
                          iconColor: c.secondary,
                          iconBg: c.secondaryLight,
                          title: '경기 규칙 & 로컬 룰',
                          subtitle: 'FIBA 기본 농구 규정 · 로컬 룰 ${state.rulesCount}건',
                          onTap: () => bloc.dispatch(
                            const MoreOpenTabRequested(IcfTab.rules),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _SectionLabel(title: '앱 설정'),
                  const SizedBox(height: 10),
                  IcfCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: c.surfaceHover,
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Icon(
                                  isDark
                                      ? Icons.wb_sunny_outlined
                                      : Icons.dark_mode_outlined,
                                  size: 20,
                                  color: c.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '다크 모드',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isDark
                                          ? '네온 코트 다크 테마 적용 중'
                                          : '프리미엄 라이트 테마 적용 중',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              Switch.adaptive(
                                key: const Key('more-theme-switch'),
                                value: isDark,
                                activeTrackColor: c.primary,
                                onChanged: (_) => onToggleTheme(),
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 1, thickness: 1, color: c.border),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: state.isRemoteConnected
                                      ? c.successLight
                                      : c.surfaceHover,
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Icon(
                                  state.isRemoteConnected
                                      ? Icons.cloud_done_outlined
                                      : Icons.cloud_off_outlined,
                                  size: 20,
                                  color: state.isRemoteConnected
                                      ? c.success
                                      : c.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '데이터 동기화',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      state.isRemoteConnected
                                          ? '팀원과 실시간 데이터 공유 중'
                                          : '오프라인 로컬 캐시로 동작 중',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              IcfBadge(
                                label: state.isRemoteConnected
                                    ? '실시간 연결'
                                    : '로컬 캐시',
                                variant: state.isRemoteConnected
                                    ? IcfBadgeVariant.success
                                    : IcfBadgeVariant.neutral,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: c.textMuted, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _MoreMenuTile extends StatelessWidget {
  const _MoreMenuTile({
    required this.tileKey,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final Key tileKey;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return InkWell(
      key: tileKey,
      onTap: onTap,
      hoverColor: c.surfaceHover.withValues(alpha: 0.5),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, size: 21, color: iconColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, size: 22, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}
