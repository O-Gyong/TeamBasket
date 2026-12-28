import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/core/theme/app_theme.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/schedule/schedule.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/team_data_fixtures.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Schedule domain use cases & helpers', () {
    test('AutoFinishPastGames finishes only past unfinished games', () {
      const useCase = AutoFinishPastGames();
      final now = DateTime(2026, 12, 8, 14);

      final result = useCase(const [
        ScheduleGame(id: 'past', opponent: '지난팀', date: '2026-12-07'),
        ScheduleGame(id: 'today', opponent: '오늘팀', date: '2026-12-08'),
        ScheduleGame(id: 'future', opponent: '미래팀', date: '2026-12-15'),
      ], now: now);

      expect(result.changed, isTrue);
      expect(result.games[0].finished, isTrue);
      expect(result.games[1].finished, isFalse);
      expect(result.games[2].finished, isFalse);

      // Re-running on updated games reports no change.
      final second = useCase(result.games, now: now);
      expect(second.changed, isFalse);
    });

    test('FilterAndSortSchedule filters all/upcoming/finished and sorts descending', () {
      const useCase = FilterAndSortSchedule();
      final now = DateTime(2026, 12, 8);
      const games = [
        ScheduleGame(
          id: 'g1',
          opponent: '1번',
          date: '2026-12-01',
          finished: true,
        ),
        ScheduleGame(id: 'g2', opponent: '2번', date: '2026-12-10'),
        ScheduleGame(id: 'g3', opponent: '3번', date: '2026-12-20'),
        ScheduleGame(
          id: 'g4',
          opponent: '4번',
          date: '2026-12-05',
          finished: true,
        ),
      ];

      expect(
        useCase(
          games,
          filter: ScheduleFilter.all,
          now: now,
        ).map((g) => g.id).toList(),
        ['g3', 'g2', 'g4', 'g1'],
      );
      expect(
        useCase(
          games,
          filter: ScheduleFilter.upcoming,
          now: now,
        ).map((g) => g.id).toList(),
        ['g3', 'g2'],
      );
      expect(
        useCase(
          games,
          filter: ScheduleFilter.finished,
          now: now,
        ).map((g) => g.id).toList(),
        ['g4', 'g1'],
      );
    });

    test('parseGameLocation parses "장소명 (주소)" and builds Naver Map URL', () {
      final withAddr = parseGameLocation('인창체육관 (경기 구리시 인창동 123)');
      expect(withAddr.name, '인창체육관');
      expect(withAddr.address, '경기 구리시 인창동 123');
      expect(withAddr.mapQuery, '경기 구리시 인창동 123');
      expect(
        withAddr.naverMapSearchUri.toString(),
        'https://map.naver.com/v5/search/${Uri.encodeComponent('경기 구리시 인창동 123')}',
      );

      final plain = parseGameLocation('올림픽공원 농구코트 A');
      expect(plain.name, '올림픽공원 농구코트 A');
      expect(plain.hasAddress, isFalse);
      expect(plain.mapQuery, '올림픽공원 농구코트 A');
    });

    test(
      'parseParticipants counts & sorts Korean names and handles empty/미정',
      () {
        expect(parseParticipants('홍길동, 강백호, 서태웅, '), ['강백호', '서태웅', '홍길동']);
        expect(parseParticipants('참가자 미정'), isEmpty);
        expect(parseParticipants('   '), isEmpty);
      },
    );

    test('resolveGameStatusBadge returns 예정 / WIN / LOSE / 종료 accurately', () {
      expect(
        resolveGameStatusBadge(
          const ScheduleGame(id: '1', opponent: 'A', date: '2026-12-20'),
        ),
        GameStatusBadge.upcoming,
      );
      expect(
        resolveGameStatusBadge(
          const ScheduleGame(
            id: '2',
            opponent: 'A',
            date: '2026-12-01',
            finished: true,
            ourScore: 70,
            oppScore: 60,
          ),
        ),
        GameStatusBadge.win,
      );
      expect(
        resolveGameStatusBadge(
          const ScheduleGame(
            id: '3',
            opponent: 'A',
            date: '2026-12-01',
            finished: true,
            ourScore: 55,
            oppScore: 62,
          ),
        ),
        GameStatusBadge.lose,
      );
      expect(
        resolveGameStatusBadge(
          const ScheduleGame(
            id: '4',
            opponent: 'A',
            date: '2026-12-01',
            finished: true,
            ourScore: 60,
            oppScore: 60,
          ),
        ),
        GameStatusBadge.draw,
      );
      expect(
        resolveGameStatusBadge(
          const ScheduleGame(
            id: '5',
            opponent: 'A',
            date: '2026-12-01',
            finished: true,
          ),
        ),
        GameStatusBadge.draw,
      );
    });
  });

  group('ScheduleBloc MVI tests', () {
    test('auto-finishes past games on start, supports CRUD, filter, and map effect', () async {
      final repo = TeamDataRepositoryImpl();
      addTearDown(repo.dispose);

      await replaceItems(repo, TeamDataKey.schedule, const [
        ScheduleGame(
          id: 's_past',
          opponent: '어제팀',
          date: '2026-12-01',
          location: '구리체육관 (경기 구리시)',
        ),
        ScheduleGame(
          id: 's_next',
          opponent: '내일팀',
          date: '2026-12-10',
          location: '인창체육관',
        ),
      ]);

      final bloc = ScheduleBloc(repository: repo, now: DateTime(2026, 12, 8));
      addTearDown(bloc.close);

      final effects = <ScheduleEffect>[];
      final sub = bloc.effects.listen(effects.add);
      addTearDown(sub.cancel);

      bloc.dispatch(const ScheduleStarted());
      await Future<void>.delayed(Duration.zero);

      // Past game auto-finished and persisted to repository
      expect(
        repo.currentSnapshot.schedule
            .firstWhere((g) => g.id == 's_past')
            .finished,
        isTrue,
      );

      // Filter to upcoming only
      bloc.dispatch(const ScheduleFilterChanged(ScheduleFilter.upcoming));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.filteredGames.map((g) => g.id).toList(), ['s_next']);

      // Open Naver Map emits URL effect
      bloc.dispatch(
        ScheduleOpenMapRequested(repo.currentSnapshot.schedule.first),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        effects
            .whereType<ScheduleOpenExternalUrlEffect>()
            .single
            .uri
            .toString(),
        contains('https://map.naver.com/v5/search/'),
      );

      // Delete game
      bloc.dispatch(const ScheduleDeleteConfirmed('s_next'));
      await Future<void>.delayed(Duration.zero);
      expect(repo.currentSnapshot.schedule.length, 1);
    });
  });

  group('SchedulePage widget tests', () {
    testWidgets(
      'supports filtering, Naver Map launch, create/edit/delete CRUD on Desktop',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final repo = TeamDataRepositoryImpl();
        addTearDown(repo.dispose);
        await replaceItems(repo, TeamDataKey.schedule, const [
          ScheduleGame(
            id: 's1',
            opponent: '강남 불스',
            date: '2026-12-02',
            time: '19:00~21:00',
            location: '인창체육관 (경기 구리시 인창동)',
            participants: '홍길동, 강백호',
            finished: true,
            ourScore: 72,
            oppScore: 65,
          ),
        ]);

        Uri? launchedUri;
        await tester.pumpWidget(
          RepositoryProvider<TeamDataRepository>.value(
            value: repo,
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SchedulePage(
                    now: DateTime(2026, 12, 8),
                    onLaunchUrl: (uri) async => launchedUri = uri,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify card details: WIN badge, score, sorted participants, location
        expect(find.text('강남 불스'), findsOneWidget);
        expect(find.text('WIN'), findsOneWidget);
        expect(find.text('72 : 65'), findsOneWidget);
        expect(find.text('2명 참가'), findsOneWidget);
        expect(find.text('강백호, 홍길동'), findsOneWidget);

        // Tap location to open Naver Map
        await tester.tap(find.byKey(const Key('btn-map-schedule-s1')));
        await tester.pumpAndSettle();
        expect(
          launchedUri.toString(),
          'https://map.naver.com/v5/search/${Uri.encodeComponent('경기 구리시 인창동')}',
        );

        // Create a new finished game via modal
        await tester.tap(find.byKey(const Key('btn-open-schedule-modal')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('field-schedule-opponent')),
          '스나이퍼스 BB',
        );
        await tester.enterText(
          find.byKey(const Key('field-schedule-date')),
          '2026-12-15',
        );
        await tester.enterText(
          find.byKey(const Key('field-schedule-time-start')),
          '20:00',
        );
        await tester.enterText(
          find.byKey(const Key('field-schedule-time-end')),
          '22:00',
        );
        await tester.enterText(
          find.byKey(const Key('field-schedule-location')),
          '구리체육관',
        );
        await tester.tap(find.byKey(const Key('checkbox-schedule-finished')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('field-schedule-our-score')),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const Key('field-schedule-our-score')),
          '50',
        );
        await tester.enterText(
          find.byKey(const Key('field-schedule-opp-score')),
          '60',
        );
        await tester.tap(find.byKey(const Key('btn-save-schedule')));
        await tester.pumpAndSettle();

        expect(find.text('스나이퍼스 BB'), findsOneWidget);
        expect(find.text('LOSE'), findsOneWidget);

        // Delete first game via confirmation dialog
        await tester.tap(find.byKey(const Key('btn-delete-schedule-s1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn-confirm-delete-schedule')));
        await tester.pumpAndSettle();

        expect(find.text('강남 불스'), findsNothing);
        expect(find.text('스나이퍼스 BB'), findsOneWidget);
      },
    );

    testWidgets('renders cleanly on narrow Mobile (360px) without overflow', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = TeamDataRepositoryImpl();
      addTearDown(repo.dispose);
      // 페이지가 실제 시각으로 지난 경기를 자동 종료하므로, 항상 미래인 날짜를 씁니다.
      final future = DateTime.now().add(const Duration(days: 30));
      final futureDate =
          '${future.year}-${future.month.toString().padLeft(2, '0')}-${future.day.toString().padLeft(2, '0')}';
      await replaceItems(repo, TeamDataKey.schedule, [
        ScheduleGame(
          id: 'm1',
          opponent: '매우 긴 상대 농구팀 이름 테스트',
          date: futureDate,
          time: '19:00~21:00',
          location: '인창체육관 (경기도 구리시 인창동 아주 긴 도로명 주소 123-45)',
          participants: '홍길동, 김철수, 이영희, 박지성',
        ),
      ]);

      await tester.pumpWidget(
        RepositoryProvider<TeamDataRepository>.value(
          value: repo,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: Padding(padding: EdgeInsets.all(16), child: SchedulePage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('매우 긴 상대 농구팀 이름 테스트'), findsOneWidget);
      expect(find.text('예정'), findsOneWidget);
      expect(find.text('4명 참가'), findsOneWidget);
    });
  });
}
