import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/core/layout/nav_tab.dart';
import 'package:team_basket/core/theme/theme_controller.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/dashboard/dashboard.dart';
import 'package:team_basket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/team_data_fixtures.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ComputeDashboardSummary UseCase', () {
    const useCase = ComputeDashboardSummary();

    test('handles empty schedule state', () {
      final summary = useCase(
        schedule: const [],
        roster: const [],
        tactics: const [],
        now: DateTime(2026, 12, 7, 10),
      );

      expect(summary.nextGame, isNull);
      expect(summary.upcomingCount, 0);
      expect(summary.rosterCount, 0);
      expect(summary.heroSubtitle, '대회나 연습경기가 있다면 경기 일정을 추가하여 카운트다운을 가동하세요!');
    });

    test('filters out past/finished games, sorts ascending, caps top 3, reverses tactics', () {
      final now = DateTime(2026, 12, 7, 12);
      final schedule = [
        const ScheduleGame(id: 'past', opponent: '지난경기', date: '2026-12-01'),
        const ScheduleGame(
          id: 'done',
          opponent: '종료경기',
          date: '2026-12-20',
          finished: true,
        ),
        const ScheduleGame(id: 'g4', opponent: '4번째팀', date: '2026-12-25'),
        const ScheduleGame(
          id: 'g2',
          opponent: '2번째팀',
          date: '2026-12-12',
          location: '구리체육관',
          time: '19:00~21:00',
        ),
        const ScheduleGame(
          id: 'g1',
          opponent: '1번째팀',
          date: '2026-12-10',
          location: '인창체육관',
          time: '20:00~22:00',
          participants: '홍길동, 김철수',
        ),
        const ScheduleGame(id: 'g3', opponent: '3번째팀', date: '2026-12-18'),
      ];

      final tactics = [
        const TacticItem(id: 't1', title: '전술 1'),
        const TacticItem(id: 't2', title: '전술 2'),
        const TacticItem(id: 't3', title: '전술 3'),
        const TacticItem(id: 't4', title: '전술 4'),
      ];

      final summary = useCase(
        schedule: schedule,
        roster: const [
          RosterPlayer(id: 'r1', name: '김철수', number: '7', position: 'PG'),
          RosterPlayer(id: 'r2', name: '이영희', number: '11', position: 'SG'),
        ],
        tactics: tactics,
        now: now,
      );

      expect(summary.upcomingCount, 4);
      expect(summary.totalGamesCount, 6);
      expect(summary.rosterCount, 2);
      expect(summary.nextGame?.id, 'g1');
      expect(summary.nextGameDiffDays, 3);
      expect(summary.upcomingTop3.map((g) => g.id).toList(), [
        'g1',
        'g2',
        'g3',
      ]);
      expect(summary.recentTacticsTop3.map((t) => t.id).toList(), [
        't4',
        't3',
        't2',
      ]);
      expect(summary.heroSubtitle, contains('인창체육관'));
      expect(summary.heroSubtitle, contains('2026-12-10(목)'));
      expect(summary.heroSubtitle, contains('홍길동, 김철수'));
    });

    test('computes D-Day when next game is today', () {
      final now = DateTime(2026, 12, 7, 15, 30);
      final summary = useCase(
        schedule: const [
          ScheduleGame(
            id: 'today',
            opponent: '오늘상대팀',
            date: '2026-12-07',
            location: '체육관',
            time: '19:00~21:00',
          ),
        ],
        roster: const [],
        tactics: const [],
        now: now,
      );

      expect(summary.nextGameDiffDays, 0);
      expect(formatDDayLabel(summary.nextGameDiffDays!), 'D-Day');
      expect(summary.heroSubtitle, '장소: 체육관 | 시간: 19:00~21:00 | 참가자: 미정');
    });
  });

  group('DashboardBloc MVI tests', () {
    test('reacts to repository stream updates and emits one-shot navigation effects', () async {
      final repo = TeamDataRepositoryImpl();
      addTearDown(repo.dispose);

      final bloc = DashboardBloc(repository: repo, now: DateTime(2026, 12, 7));
      addTearDown(bloc.close);

      final emittedEffects = <DashboardEffect>[];
      final effectSub = bloc.effects.listen(emittedEffects.add);
      addTearDown(effectSub.cancel);

      bloc.dispatch(const DashboardStarted());
      await Future<void>.delayed(Duration.zero);

      expect(bloc.state.summary.upcomingCount, 0);

      await replaceItems(repo, TeamDataKey.schedule, const [
        ScheduleGame(id: 's1', opponent: '실시간상대', date: '2026-12-09'),
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(bloc.state.summary.upcomingCount, 1);
      expect(bloc.state.summary.nextGameDiffDays, 2);

      bloc.dispatch(const DashboardOpenTabRequested(IcfTab.schedule));
      bloc.dispatch(const DashboardOpenTacticRequested('t_42'));
      await Future<void>.delayed(Duration.zero);

      expect(emittedEffects.length, 2);
      expect(emittedEffects[0], isA<DashboardNavigateToTabEffect>());
      expect(
        (emittedEffects[0] as DashboardNavigateToTabEffect).tab,
        IcfTab.schedule,
      );
      expect(emittedEffects[1], isA<DashboardNavigateToTacticEffect>());
      expect(
        (emittedEffects[1] as DashboardNavigateToTacticEffect).tacticId,
        't_42',
      );
    });
  });

  group('DashboardPage widget tests', () {
    testWidgets(
      'renders stats, upcoming games, recent tactics, dark mode, and tactic deep-link on Desktop',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final repository = TeamDataRepositoryImpl();
        addTearDown(repository.dispose);

        await replaceItems(repository, TeamDataKey.roster, const [
          RosterPlayer(id: 'r1', name: '선수1', number: '1', position: 'PG'),
          RosterPlayer(id: 'r2', name: '선수2', number: '2', position: 'SG'),
          RosterPlayer(id: 'r3', name: '선수3', number: '3', position: 'SF'),
        ]);
        await replaceItems(repository, TeamDataKey.schedule, const [
          ScheduleGame(
            id: 's1',
            opponent: '강남 불스',
            date: '2026-12-10',
            time: '19:00~21:00',
            location: '인창체육관',
            participants: '전원',
          ),
          ScheduleGame(
            id: 's2',
            opponent: '구리 레이커스',
            date: '2026-12-15',
            time: '20:00~22:00',
            location: '구리체육관',
          ),
        ]);
        await replaceItems(repository, TeamDataKey.tactics, const [
          TacticItem(id: 't1', title: '혼즈 셋', desc: '엘보 투맨 게임'),
          TacticItem(id: 't2', title: '2-3 존 브레이크', desc: '하이포스트 공략'),
        ]);

        final themeController = ThemeController(initialMode: ThemeMode.dark);
        await tester.pumpWidget(
          IcfApp(
            themeController: themeController,
            repository: repository,
            today: DateTime(2026, 12, 7),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('dashboard-hero-card')), findsOneWidget);
        expect(find.textContaining('강남 불스'), findsWidgets);
        expect(find.textContaining('D-3'), findsWidgets);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);

        expect(find.text('2-3 존 브레이크'), findsOneWidget);
        await tester.tap(find.byKey(const Key('dashboard-tactic-t2')));
        await tester.pumpAndSettle();

        expect(find.text('📋 작전 노트'), findsOneWidget);
        expect(find.text('2-3 존 브레이크'), findsWidgets);
      },
    );

    testWidgets(
      'renders empty states and tab navigation without overflow on Mobile (360px)',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final repository = TeamDataRepositoryImpl();
        addTearDown(repository.dispose);

        await tester.pumpWidget(
          IcfApp(repository: repository, today: DateTime(2026, 12, 7)),
        );
        await tester.pumpAndSettle();

        expect(find.text('예정된 경기가 없습니다.'), findsOneWidget);
        expect(find.text('등록된 전술이 없습니다.'), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn-hero-schedule')));
        await tester.pumpAndSettle();
        expect(find.text('대회 일정 관리'), findsWidgets);
      },
    );
  });
}
