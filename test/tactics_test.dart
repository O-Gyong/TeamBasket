import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/core/theme/app_theme.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/tactics/tactics.dart';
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
  int uploadCalls = 0;

  @override
  Future<List<MediaItem>> pickImages() async => const [];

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

  group('Tactics board math & compatibility use cases', () {
    test('half <-> full coordinate conversion is lossless including right-half tokens', () {
      const fullTokens = [
        TacticToken(
          id: 'left',
          label: '1',
          role: 'PG',
          type: 'offense',
          x: 30,
          y: 40,
        ),
        TacticToken(
          id: 'right',
          label: '2',
          role: 'SG',
          type: 'offense',
          x: 75,
          y: 60,
        ),
      ];
      const fullRoutes = [
        TacticRoute(
          points: [CourtPoint(x: 25, y: 20), CourtPoint(x: 70, y: 80)],
          color: '#08541c',
          tool: 'arrow',
        ),
      ];

      final toHalf = convertCourtViewCoordinates(
        fromView: 'full',
        toView: 'half',
        tokens: fullTokens,
        routes: fullRoutes,
      );
      expect(toHalf.tokens[0].x, 60);
      expect(toHalf.tokens[1].x, 150); // No clamping -> preserved!
      expect(toHalf.routes.single.points[0].x, 50);
      expect(toHalf.routes.single.points[1].x, 140);

      final backToFull = convertCourtViewCoordinates(
        fromView: 'half',
        toView: 'full',
        tokens: toHalf.tokens,
        routes: toHalf.routes,
      );
      expect(backToFull.tokens[0].x, 30);
      expect(backToFull.tokens[1].x, 75);
      expect(backToFull.routes.single.points[0].x, 25);
      expect(backToFull.routes.single.points[1].x, 70);
    });

    test('screen <-> court percent roundtrips in both landscape and portrait modes', () {
      for (final isPortrait in [false, true]) {
        const w = 400.0;
        const h = 500.0;
        const origX = 62.5;
        const origY = 28.0;

        final screen = courtPercentToScreen(
          xPercent: origX,
          yPercent: origY,
          boardWidth: w,
          boardHeight: h,
          isPortrait: isPortrait,
        );
        final roundtrip = screenToCourtPercent(
          dx: screen.dx,
          dy: screen.dy,
          boardWidth: w,
          boardHeight: h,
          isPortrait: isPortrait,
        );
        expect(roundtrip.x, closeTo(origX, 0.05));
        expect(roundtrip.y, closeTo(origY, 0.05));
      }
    });

    test('parses both legacy startX/startY/endX/endY and modern points route formats', () {
      final legacy = TacticRoute.fromJson({
        'startX': 10,
        'startY': 20,
        'endX': 80,
        'endY': 60,
        'color': '#d32f2f',
        'tool': 'line',
      });
      expect(legacy.points.length, 2);
      expect(legacy.points.first, const CourtPoint(x: 10, y: 20));
      expect(legacy.points.last, const CourtPoint(x: 80, y: 60));
      expect(legacy.color, '#d32f2f');
      expect(legacy.tool, 'line');

      final modern = TacticRoute.fromJson({
        'points': [
          {'x': 15, 'y': 25},
          {'x': 45, 'y': 55},
          {'x': 75, 'y': 35},
        ],
      });
      expect(modern.points.length, 3);
      expect(modern.color, '#08541c');
      expect(modern.tool, 'arrow');
    });

    test(
      'point-to-segment distance and eraser hit-test accurately detect routes',
      () {
        expect(
          distancePointToSegment(px: 50, py: 10, ax: 0, ay: 0, bx: 100, by: 0),
          closeTo(10.0, 0.001),
        );
        expect(
          distancePointToSegment(px: 120, py: 0, ax: 0, ay: 0, bx: 100, by: 0),
          closeTo(20.0, 0.001),
        );

        const routes = [
          TacticRoute(
            points: [CourtPoint(x: 10, y: 50), CourtPoint(x: 90, y: 50)],
          ),
          TacticRoute(
            points: [CourtPoint(x: 50, y: 10), CourtPoint(x: 50, y: 90)],
          ),
        ];

        // Hit on vertical route (index 1, topmost) at center (200, 250) on 400x500 board
        expect(
          findHitRouteIndex(
            routes: routes,
            tapX: 200,
            tapY: 250,
            boardWidth: 400,
            boardHeight: 500,
            isPortrait: false,
          ),
          1,
        );

        // Hit on horizontal route only at (80, 250)
        expect(
          findHitRouteIndex(
            routes: routes,
            tapX: 80,
            tapY: 250,
            boardWidth: 400,
            boardHeight: 500,
            isPortrait: false,
          ),
          0,
        );

        // Miss far away at corner (10, 10)
        expect(
          findHitRouteIndex(
            routes: routes,
            tapX: 10,
            tapY: 10,
            boardWidth: 400,
            boardHeight: 500,
            isPortrait: false,
          ),
          -1,
        );
      },
    );
  });

  group('TacticsBloc MVI tests', () {
    test('handles token move clamping, draw route threshold, erase, court toggle, and save with upload', () async {
      final repo = TeamDataRepositoryImpl();
      addTearDown(repo.dispose);
      final mediaRepo = _FakeMediaRepo();

      final bloc = TacticsBloc(
        repository: repo,
        mediaStorageRepository: mediaRepo,
      );
      addTearDown(bloc.close);

      bloc.dispatch(const TacticsStarted());
      await Future<void>.delayed(Duration.zero);

      // Move token with out-of-range coordinates -> clamped to 2..98
      bloc.dispatch(
        const TacticsTokenMoved(tokenId: 'token-off-pg', x: 105, y: -5),
      );
      await Future<void>.delayed(Duration.zero);
      final movedPg = bloc.state.tokens.firstWhere(
        (t) => t.id == 'token-off-pg',
      );
      expect(movedPg.x, 98.0);
      expect(movedPg.y, 2.0);

      // Draw a route (small move ignored, large move appended, commit on end)
      bloc.dispatch(const TacticsToolModeSelected(BoardToolMode.draw));
      bloc.dispatch(const TacticsDrawStarted(CourtPoint(x: 20, y: 20)));
      bloc.dispatch(
        const TacticsDrawUpdated(CourtPoint(x: 21, y: 21)),
      ); // < 2.5% ignored
      bloc.dispatch(const TacticsDrawUpdated(CourtPoint(x: 50, y: 50)));
      bloc.dispatch(const TacticsDrawEnded());
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.routes.length, 1);
      expect(bloc.state.routes.single.points.length, 2);

      // Toggle half -> full -> half preserves coordinates
      bloc.dispatch(const TacticsCourtViewChanged('full'));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.courtView, 'full');
      expect(bloc.state.routes.single.points.first.x, 10.0);

      // Save tactic with pending media
      bloc.dispatch(
        TacticsFormMediaAdded([
          MediaItem(type: 'image', name: 'play.png', bytes: _samplePng),
        ]),
      );
      bloc.dispatch(
        const TacticsSaveRequested(
          title: '혼즈 오펜스',
          desc: '하이 포스트 투맨 게임',
          links: ['https://youtu.be/horns'],
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(mediaRepo.uploadCalls, 1);
      expect(repo.currentSnapshot.tactics.length, 1);
      final saved = repo.currentSnapshot.tactics.single;
      expect(saved.title, '혼즈 오펜스');
      expect(saved.courtView, 'full');
      expect(saved.media.single.hasRemoteUrl, isTrue);
      expect(saved.media.single.bytes, isNull);

      // Erase route
      bloc.dispatch(const TacticsRouteErasedAt(0));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.routes, isEmpty);
    });
  });

  group('TacticsPage widget tests', () {
    testWidgets(
      'supports modes, settings, zones drawer, fullscreen, and tactic CRUD on Desktop (Dark)',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final repo = TeamDataRepositoryImpl();
        addTearDown(repo.dispose);
        await replaceItems(repo, TeamDataKey.tactics, const [
          TacticItem(
            id: 't_init',
            title: '2-3 존 브레이크',
            desc: '하이포스트 플래시',
            courtView: 'half',
            tokens: DefaultTeamData.halfCourtTokens,
            routes: [
              TacticRoute(
                points: [CourtPoint(x: 30, y: 30), CourtPoint(x: 60, y: 60)],
              ),
            ],
          ),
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
              theme: AppTheme.dark(),
              home: const Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(20),
                  child: TacticsPage(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 11 tokens rendered on board
        expect(
          find.byKey(const Key('board-token-token-off-pg')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('board-token-token-ball')), findsOneWidget);

        // Open draw mode -> draw options toolbar appears
        await tester.tap(find.byKey(const Key('mode-draw')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('draw-toolbar')), findsOneWidget);

        // Open view settings -> toggle full court & portrait rotation
        await tester.tap(find.byKey(const Key('btn-board-settings-toggle')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('board-settings-panel')), findsOneWidget);
        await tester.tap(find.byKey(const Key('court-full')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn-toggle-rotation')));
        await tester.pumpAndSettle();
        expect(find.text('가로 보기 전환'), findsOneWidget);

        // Open zones drawer
        await tester.tap(find.byKey(const Key('btn-board-zones-toggle')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('board-zones-drawer')), findsOneWidget);

        // Select saved tactic -> notes card appears
        await tester.ensureVisible(
          find.byKey(const Key('saved-tactic-t_init')),
        );
        await tester.tap(find.byKey(const Key('saved-tactic-t_init')));
        await tester.pumpAndSettle();
        expect(find.text('📋 작전 노트'), findsOneWidget);
        expect(find.text('하이포스트 플래시'), findsWidgets);

        // Delete saved tactic
        await tester.ensureVisible(
          find.byKey(const Key('btn-delete-tactic-t_init')),
        );
        await tester.tap(find.byKey(const Key('btn-delete-tactic-t_init')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn-confirm-delete-tactic')));
        await tester.pumpAndSettle();
        expect(find.text('등록된 전술이 없습니다.'), findsOneWidget);
      },
    );

    testWidgets('renders cleanly on Mobile (360px) without overflow', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = TeamDataRepositoryImpl();
      addTearDown(repo.dispose);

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
              body: Padding(padding: EdgeInsets.all(12), child: TacticsPage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tactics-court-surface')), findsOneWidget);
      expect(find.byKey(const Key('mode-move')), findsOneWidget);
    });
  });
}
