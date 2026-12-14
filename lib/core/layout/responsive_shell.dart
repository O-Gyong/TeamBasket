import 'package:team_basket/core/layout/nav_tab.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// 데스크톱 사이드바 ↔ 모바일 하단 탭바 전환 기준 너비 (`AGENTS.md` 규칙).
const double kDesktopBreakpoint = 900;

/// 원본 웹(`app.js`)과 동일한 한국어 오늘 날짜 포맷 (`YYYY. MM. DD (요일)`).
String formatKoreanDate(DateTime date) {
  const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
  final year = date.year.toString();
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  final weekday = weekdays[date.weekday - 1];
  return '$year. $month. $day ($weekday)';
}

/// 화면 너비에 따라 좌측 사이드바(>= 900px) 또는 하단 탭바(< 900px)로 자동 전환되는 반응형 앱 셸.
class ResponsiveShell extends StatelessWidget {
  const ResponsiveShell({
    super.key,
    required this.currentTab,
    required this.onTabSelected,
    required this.isDark,
    required this.onToggleTheme,
    required this.child,
    this.sidebarFooter,
    this.today,
  });

  final IcfTab currentTab;
  final ValueChanged<IcfTab> onTabSelected;
  final bool isDark;
  final VoidCallback onToggleTheme;
  final Widget child;
  final DateTime? today;

  /// 데스크톱 사이드바 하단 영역 (예: 계정 정보). `null`이면 기본 팀 정보 표시.
  final Widget? sidebarFooter;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final dateText = formatKoreanDate(today ?? DateTime.now());

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= kDesktopBreakpoint;

        if (isDesktop) {
          return Scaffold(
            backgroundColor: c.bg,
            body: Row(
              children: [
                _DesktopSidebar(
                  currentTab: currentTab,
                  onTabSelected: onTabSelected,
                  footer: sidebarFooter,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _MainHeader(
                        tab: currentTab,
                        dateText: dateText,
                        isDark: isDark,
                        onToggleTheme: onToggleTheme,
                        compact: false,
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
                          child: child,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return PopScope(
          canPop: !currentTab.isMoreSubTab,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && currentTab.isMoreSubTab) {
              onTabSelected(IcfTab.more);
            }
          },
          child: Scaffold(
            backgroundColor: c.bg,
            body: SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MainHeader(
                    tab: currentTab,
                    dateText: dateText,
                    isDark: isDark,
                    onToggleTheme: onToggleTheme,
                    compact: true,
                    onBackToMore: currentTab.isMoreSubTab
                        ? () => onTabSelected(IcfTab.more)
                        : null,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: child,
                    ),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.borderStrong)),
              ),
              child: NavigationBar(
                key: const Key('mobile-bottom-nav'),
                selectedIndex: currentTab.mobileNavIndex,
                onDestinationSelected: (index) =>
                    onTabSelected(IcfTab.mobileTabs[index]),
                destinations: [
                  for (final tab in IcfTab.mobileTabs)
                    NavigationDestination(
                      icon: Icon(tab.icon),
                      selectedIcon: Icon(tab.activeIcon),
                      label: tab.mobileLabel,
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

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.currentTab,
    required this.onTabSelected,
    this.footer,
  });

  final IcfTab currentTab;
  final ValueChanged<IcfTab> onTabSelected;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return Container(
      key: const Key('desktop-sidebar'),
      width: 264,
      decoration: BoxDecoration(
        color: c.bgSoft,
        border: Border(right: BorderSide(color: c.border)),
      ),
      child: Column(
        children: [
          Container(
            height: 80,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.asset(
                    'assets/images/icf-logo.png',
                    width: 32,
                    height: 32,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.sports_basketball_rounded,
                      size: 30,
                      color: c.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                ShaderMask(
                  shaderCallback: (bounds) =>
                      LinearGradient(colors: [c.textPrimary, c.primary])
                          .createShader(bounds),
                  child: const Text(
                    'ICF',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
              children: [
                for (final tab in IcfTab.desktopTabs) ...[
                  _SidebarNavItem(
                    tab: tab,
                    selected: tab == currentTab,
                    onTap: () => onTabSelected(tab),
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.bg,
              border: Border(top: BorderSide(color: c.border)),
            ),
            child:
                footer ??
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: c.surfaceHover,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.sports_basketball_rounded,
                        size: 20,
                        color: c.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TeamBasket',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: c.textPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          Text(
                            '대회 준비 워크스페이스',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
          ),
        ],
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final IcfTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return Material(
      color: selected ? c.primaryLight : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        hoverColor: selected ? c.primaryLight : c.surfaceHover,
        child: SizedBox(
          height: 48,
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 3.5,
                height: selected ? 26 : 0,
                decoration: BoxDecoration(
                  gradient: c.primaryGradient,
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                selected ? tab.activeIcon : tab.icon,
                size: 20,
                color: selected ? c.primary : c.textSecondary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  tab.navLabel,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? c.primary : c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MainHeader extends StatelessWidget {
  const _MainHeader({
    required this.tab,
    required this.dateText,
    required this.isDark,
    required this.onToggleTheme,
    required this.compact,
    this.onBackToMore,
  });

  final IcfTab tab;
  final String dateText;
  final bool isDark;
  final VoidCallback onToggleTheme;
  final bool compact;
  final VoidCallback? onBackToMore;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (onBackToMore != null)
                  Tooltip(
                    message: '더보기로 돌아가기',
                    child: Material(
                      color: c.surface,
                      shape: CircleBorder(side: BorderSide(color: c.border)),
                      child: InkWell(
                        key: const Key('btn-more-back'),
                        onTap: onBackToMore,
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: 36,
                          height: 36,
                          child: Icon(
                            Icons.arrow_back_rounded,
                            size: 20,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.asset(
                      'assets/images/icf-logo.png',
                      width: 26,
                      height: 26,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.sports_basketball_rounded,
                        size: 24,
                        color: c.primary,
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tab.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(width: 8),
                _ThemeToggleButton(isDark: isDark, onPressed: onToggleTheme),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  tab.subtitle,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                _DateBadge(dateText: dateText, compact: true),
              ],
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 28, 32, 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tab.title,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  tab.subtitle,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          _ThemeToggleButton(isDark: isDark, onPressed: onToggleTheme),
          const SizedBox(width: 12),
          _DateBadge(dateText: dateText, compact: false),
        ],
      ),
    );
  }
}

class _ThemeToggleButton extends StatelessWidget {
  const _ThemeToggleButton({required this.isDark, required this.onPressed});

  final bool isDark;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Tooltip(
      message: isDark ? '라이트 모드로 전환' : '다크 모드로 전환',
      child: Material(
        color: c.surface,
        shape: CircleBorder(side: BorderSide(color: c.border)),
        child: InkWell(
          key: const Key('btn-theme-toggle'),
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(
              isDark ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
              size: 20,
              color: c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _DateBadge extends StatelessWidget {
  const _DateBadge({required this.dateText, required this.compact});

  final String dateText;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Container(
      key: const Key('date-badge'),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 14,
        vertical: compact ? 5 : 9,
      ),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.shadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.calendar_today_outlined,
            size: compact ? 13 : 15,
            color: c.textSecondary,
          ),
          const SizedBox(width: 6),
          Text(
            dateText,
            style: TextStyle(
              fontSize: compact ? 12 : 13.5,
              fontWeight: FontWeight.w500,
              color: c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
