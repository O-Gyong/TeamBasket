import 'package:material_ui/material_ui.dart';

/// ICF 앱의 메인 탭 정의 (데스크톱 사이드바 6탭 + 모바일 하단 5탭 '더보기' 허브).
enum IcfTab {
  dashboard(
    id: 'dashboard',
    navLabel: '대시보드',
    mobileLabel: '홈',
    title: '대시보드',
    subtitle: '농구 대회 준비 및 활동 요약',
    icon: Icons.grid_view_outlined,
    activeIcon: Icons.grid_view_rounded,
  ),
  schedule(
    id: 'schedule',
    navLabel: '대회 일정',
    mobileLabel: '일정',
    title: '대회 일정 관리',
    subtitle: '다가오는 경기 시간, 장소 및 결과 기록',
    icon: Icons.calendar_today_outlined,
    activeIcon: Icons.calendar_today_rounded,
  ),
  tactics(
    id: 'tactics',
    navLabel: '전술',
    mobileLabel: '전술',
    title: '전술',
    subtitle: '포지션 배치와 상세 공격/수비 작전 수립',
    icon: Icons.sports_basketball_outlined,
    activeIcon: Icons.sports_basketball_rounded,
  ),
  skills(
    id: 'skills',
    navLabel: '스킬',
    mobileLabel: '스킬',
    title: '스킬',
    subtitle: '농구 스킬관련 정리',
    icon: Icons.check_circle_outline_rounded,
    activeIcon: Icons.check_circle_rounded,
  ),
  rules(
    id: 'rules',
    navLabel: '경기 규칙',
    mobileLabel: '규칙',
    title: '경기 규칙',
    subtitle: '기본적인 농구 규정과 대회용 로컬 룰 요약',
    icon: Icons.menu_book_outlined,
    activeIcon: Icons.menu_book_rounded,
  ),
  roster(
    id: 'roster',
    navLabel: '팀 로스터',
    mobileLabel: '로스터',
    title: '팀 로스터',
    subtitle: '목록 및 주요 포지션 관리',
    icon: Icons.person_outline_rounded,
    activeIcon: Icons.person_rounded,
  ),
  more(
    id: 'more',
    navLabel: '더보기',
    mobileLabel: '더보기',
    title: '더보기',
    subtitle: '훈련 자료, 경기 규정 및 앱 설정',
    icon: Icons.menu_rounded,
    activeIcon: Icons.menu_rounded,
  );

  const IcfTab({
    required this.id,
    required this.navLabel,
    required this.mobileLabel,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.activeIcon,
  });

  /// 데스크톱 사이드바(>= 900px)에 표시할 6개 직접 진입 탭.
  static const List<IcfTab> desktopTabs = [
    dashboard,
    schedule,
    tactics,
    skills,
    rules,
    roster,
  ];

  /// 모바일 하단 NavigationBar(< 900px)에 표시할 5개 탭 (Material 3 표준).
  static const List<IcfTab> mobileTabs = [
    dashboard,
    schedule,
    tactics,
    roster,
    more,
  ];

  final String id;
  final String navLabel;
  final String mobileLabel;
  final String title;
  final String subtitle;
  final IconData icon;
  final IconData activeIcon;

  /// 모바일에서 '더보기' 탭 하위로 진입하는 화면 여부.
  bool get isMoreSubTab => this == IcfTab.skills || this == IcfTab.rules;

  /// 현재 탭에 대응하는 모바일 하단바 선택 인덱스.
  int get mobileNavIndex {
    final directIndex = mobileTabs.indexOf(this);
    if (directIndex != -1) return directIndex;
    return mobileTabs.indexOf(IcfTab.more);
  }
}
