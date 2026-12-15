import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/core/theme/app_theme.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/roster/roster.dart';
import 'package:team_basket/features/rules/rules.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/team_data_fixtures.dart';

final Uint8List _samplePng = Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

class _FakeMediaRepo implements MediaStorageRepository {
  _FakeMediaRepo({this.picked = const []});

  final List<MediaItem> picked;
  int uploadCalls = 0;

  @override
  Future<List<MediaItem>> pickImages() async => picked;

  @override
  Future<List<MediaItem>> uploadMediaItems(List<MediaItem> items) async {
    uploadCalls++;
    return items
        .map((m) {
          if (m.hasRemoteUrl) return m.copyWith(clearBytes: true);
          return MediaItem(
            type: m.type,
            url: 'https://firebasestorage.googleapis.com/image/${m.name}',
            name: m.name,
          );
        })
        .toList(growable: false);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('RulesBloc & RulesPage tests', () {
    test('RulesBloc validates empty inputs, adds, and deletes rules', () async {
      final repo = TeamDataRepositoryImpl();
      addTearDown(repo.dispose);
      await replaceItems(repo, TeamDataKey.rules, const []);

      final bloc = RulesBloc(repository: repo);
      addTearDown(bloc.close);

      final effects = <RulesEffect>[];
      final sub = bloc.effects.listen(effects.add);
      addTearDown(sub.cancel);

      bloc.dispatch(const RulesStarted());
      await Future<void>.delayed(Duration.zero);

      bloc.dispatch(const RulesAddRequested(title: '', desc: '설명만'));
      await Future<void>.delayed(Duration.zero);
      expect(repo.currentSnapshot.rules, isEmpty);
      expect(effects.whereType<RulesShowMessageEffect>().last.isError, isTrue);

      bloc.dispatch(const RulesAddRequested(title: '경기 시간', desc: '7분 4Q'));
      await Future<void>.delayed(Duration.zero);
      expect(repo.currentSnapshot.rules.length, 1);
      expect(effects.whereType<RulesClearInputEffect>(), hasLength(1));

      final addedId = repo.currentSnapshot.rules.single.id;
      bloc.dispatch(RulesDeleteConfirmed(addedId));
      await Future<void>.delayed(Duration.zero);
      expect(repo.currentSnapshot.rules, isEmpty);
    });

    testWidgets(
      'RulesPage renders basic rules and supports inline add/delete on Desktop & Mobile',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final repo = TeamDataRepositoryImpl();
        addTearDown(repo.dispose);
        await replaceItems(repo, TeamDataKey.rules, const [
          RuleItem(id: 'u1', title: '경기구', desc: '몰텐 BG4550'),
        ]);

        await tester.pumpWidget(
          RepositoryProvider<TeamDataRepository>.value(
            value: repo,
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const Scaffold(
                body: Padding(padding: EdgeInsets.all(16), child: RulesPage()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('기본 경기 규칙 요약'), findsOneWidget);
        expect(find.text('📌 경기구'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('input-local-rule-title')),
          '유니폼 규정',
        );
        await tester.enterText(
          find.byKey(const Key('input-local-rule-desc')),
          '상하의 통일 필수',
        );
        await tester.ensureVisible(find.byKey(const Key('btn-add-local-rule')));
        await tester.tap(find.byKey(const Key('btn-add-local-rule')));
        await tester.pumpAndSettle();

        expect(find.text('📌 유니폼 규정'), findsOneWidget);

        await tester.ensureVisible(find.byKey(const Key('btn-delete-rule-u1')));
        await tester.tap(find.byKey(const Key('btn-delete-rule-u1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn-confirm-delete-rule')));
        await tester.pumpAndSettle();

        expect(find.text('📌 경기구'), findsNothing);
      },
    );
  });

  group('RosterBloc & RosterPage tests', () {
    test(
      'RosterBloc sorts players alphabetically and uploads pending media',
      () async {
        final repo = TeamDataRepositoryImpl();
        addTearDown(repo.dispose);
        await replaceItems(repo, TeamDataKey.roster, const [
          RosterPlayer(
            id: 'r1',
            name: '홍길동',
            number: '10',
            position: 'PG',
            height: '180cm',
          ),
        ]);

        final mediaRepo = _FakeMediaRepo();
        final bloc = RosterBloc(
          repository: repo,
          mediaStorageRepository: mediaRepo,
        );
        addTearDown(bloc.close);

        bloc.dispatch(const RosterStarted());
        await Future<void>.delayed(Duration.zero);

        bloc.dispatch(
          RosterPlayerSaved(
            RosterPlayer(
              id: '',
              name: '강백호',
              number: '10',
              position: 'PF',
              media: [
                MediaItem(
                  type: 'image',
                  name: 'sakuragi.png',
                  bytes: _samplePng,
                ),
              ],
            ),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(mediaRepo.uploadCalls, 1);
        expect(bloc.state.players.map((p) => p.name).toList(), ['강백호', '홍길동']);
        final kang = bloc.state.players.first;
        expect(kang.media.single.hasRemoteUrl, isTrue);
        expect(kang.media.single.bytes, isNull);

        // Edit preserves height on existing player
        bloc.dispatch(
          const RosterPlayerSaved(
            RosterPlayer(id: 'r1', name: '홍길동', number: '7', position: 'SG'),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        final hong = repo.currentSnapshot.roster.firstWhere(
          (p) => p.id == 'r1',
        );
        expect(hong.number, '7');
        expect(hong.height, '180cm');
      },
    );

    testWidgets(
      'RosterPage renders 1~4Q lineups, player cards, lightbox, and CRUD on Desktop (Dark) & Mobile',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final repo = TeamDataRepositoryImpl();
        addTearDown(repo.dispose);
        await replaceItems(repo, TeamDataKey.lineups, const [
          LineupQuarter(id: 'q1', quarter: '1쿼터', players: '강백호, 서태웅, 채치수'),
          LineupQuarter(id: 'q2', quarter: '2쿼터', players: '정대만, 송태섭'),
          LineupQuarter(id: 'q3', quarter: '3쿼터', players: ''),
          LineupQuarter(id: 'q4', quarter: '4쿼터', players: '전원 베스트5'),
        ]);
        await replaceItems(repo, TeamDataKey.roster, [
          RosterPlayer(
            id: 'p1',
            name: '서태웅',
            number: '11',
            position: 'SF',
            media: [
              MediaItem(type: 'image', name: 'rukawa.png', bytes: _samplePng),
            ],
          ),
        ]);

        final mediaRepo = _FakeMediaRepo(
          picked: [
            MediaItem(type: 'image', name: 'new.png', bytes: _samplePng),
          ],
        );

        await tester.pumpWidget(
          MultiRepositoryProvider(
            providers: [
              RepositoryProvider<TeamDataRepository>.value(value: repo),
              RepositoryProvider<MediaStorageRepository>.value(
                value: mediaRepo,
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const Scaffold(
                body: Padding(padding: EdgeInsets.all(24), child: RosterPage()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Quarter lineups & player card
        expect(find.text('1쿼터'), findsOneWidget);
        expect(find.text('강백호, 서태웅, 채치수'), findsOneWidget);
        expect(find.text('#11'), findsOneWidget);
        expect(find.text('서태웅'), findsOneWidget);
        expect(find.text('SF'), findsOneWidget);

        // Tap avatar to open lightbox
        await tester.tap(find.byType(Image).first);
        await tester.pumpAndSettle();
        expect(find.text('rukawa.png'), findsOneWidget);
        await tester.tap(find.byTooltip('닫기'));
        await tester.pumpAndSettle();

        // Add new player via modal
        await tester.tap(find.byKey(const Key('btn-open-roster-modal')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('field-roster-name')),
          '정대만',
        );
        await tester.enterText(
          find.byKey(const Key('field-roster-number')),
          '14',
        );
        await tester.tap(find.byKey(const Key('btn-pick-roster-media')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn-save-roster')));
        await tester.pumpAndSettle();

        expect(find.text('정대만'), findsOneWidget);
        expect(find.text('#14'), findsOneWidget);
        expect(mediaRepo.uploadCalls, 1);

        // Delete player p1
        await tester.tap(find.byKey(const Key('btn-delete-roster-p1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn-confirm-delete-roster')));
        await tester.pumpAndSettle();

        expect(find.text('서태웅'), findsNothing);
        expect(find.text('정대만'), findsOneWidget);
      },
    );

    testWidgets('RosterPage renders 2-col cards cleanly on Mobile (360px)', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = TeamDataRepositoryImpl();
      addTearDown(repo.dispose);
      await replaceItems(repo, TeamDataKey.roster, const [
        RosterPlayer(id: 'p1', name: '강백호', number: '10', position: 'PF'),
        RosterPlayer(id: 'p2', name: '채치수', number: '4', position: 'C'),
      ]);

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<TeamDataRepository>.value(value: repo),
            RepositoryProvider<MediaStorageRepository>.value(
              value: _FakeMediaRepo(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: Padding(padding: EdgeInsets.all(16), child: RosterPage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('강백호'), findsOneWidget);
      expect(find.text('채치수'), findsOneWidget);
    });
  });
}
