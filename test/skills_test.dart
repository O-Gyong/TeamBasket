import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/core/theme/app_theme.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/skills/skills.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/team_data_fixtures.dart';

final Uint8List _samplePngBytes = Uint8List.fromList([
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

class _FakeMediaStorageRepository implements MediaStorageRepository {
  _FakeMediaStorageRepository({this.pickedItems = const []});

  final List<MediaItem> pickedItems;
  int uploadCallCount = 0;

  @override
  Future<List<MediaItem>> pickImages() async => pickedItems;

  @override
  Future<List<MediaItem>> uploadMediaItems(List<MediaItem> items) async {
    uploadCallCount++;
    return items
        .map((item) {
          if (item.hasRemoteUrl) {
            return item.copyWith(clearBytes: true);
          }
          return MediaItem(
            type: item.type,
            url: 'https://firebasestorage.googleapis.com/image/${item.name}',
            name: item.name,
          );
        })
        .toList(growable: false);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Skills domain use cases', () {
    test('GroupSkillsByCategory preserves insertion order and defaults empty to 기타', () {
      const useCase = GroupSkillsByCategory();
      final groups = useCase(const [
        SkillItem(id: '1', category: '슈팅', name: '자유투'),
        SkillItem(id: '2', category: '드리블', name: '크로스오버'),
        SkillItem(id: '3', category: '슈팅', name: '캐치 앤 슛'),
        SkillItem(id: '4', category: '   ', name: '기타 스킬'),
      ]);

      expect(groups.map((g) => g.category).toList(), ['슈팅', '드리블', '기타']);
      expect(groups[0].items.map((s) => s.id).toList(), ['1', '3']);
      expect(groups[2].items.single.name, '기타 스킬');
    });

    test(
      'normalizeExternalLink handles full URLs, bare hosts, and invalid values',
      () {
        expect(
          normalizeExternalLink('https://youtu.be/abc').toString(),
          'https://youtu.be/abc',
        );
        expect(
          normalizeExternalLink('youtube.com/watch?v=1').toString(),
          'https://youtube.com/watch?v=1',
        );
        expect(normalizeExternalLink('   '), isNull);
      },
    );
  });

  group('SkillsBloc MVI tests', () {
    test('uploads pending media bytes before saving and supports edit/delete/link effects', () async {
      final repo = TeamDataRepositoryImpl();
      addTearDown(repo.dispose);
      await replaceItems(repo, TeamDataKey.skills, const [
        SkillItem(id: 'k1', category: '슈팅', name: '자유투', checked: true),
      ]);

      final mediaRepo = _FakeMediaStorageRepository();
      final bloc = SkillsBloc(
        repository: repo,
        mediaStorageRepository: mediaRepo,
      );
      addTearDown(bloc.close);

      final effects = <SkillsEffect>[];
      final sub = bloc.effects.listen(effects.add);
      addTearDown(sub.cancel);

      bloc.dispatch(const SkillsStarted());
      await Future<void>.delayed(Duration.zero);

      // Save new skill with pending bytes -> uploads via MediaStorageRepository
      bloc.dispatch(
        SkillsSaved(
          SkillItem(
            id: '',
            category: '드리블',
            name: '유로스텝',
            desc: '투스텝 마무리',
            links: const ['https://youtu.be/euro'],
            media: [
              MediaItem(
                type: 'image',
                name: 'euro.png',
                bytes: _samplePngBytes,
              ),
            ],
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(mediaRepo.uploadCallCount, 1);
      final saved = repo.currentSnapshot.skills.firstWhere(
        (s) => s.name == '유로스텝',
      );
      expect(saved.media.single.hasRemoteUrl, isTrue);
      expect(saved.media.single.bytes, isNull);

      // Edit preserves checked flag
      bloc.dispatch(
        const SkillsSaved(
          SkillItem(id: 'k1', category: '슈팅', name: '자유투 루틴', checked: false),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        repo.currentSnapshot.skills.firstWhere((s) => s.id == 'k1').checked,
        isTrue,
      );

      // Open link emits URL effect
      bloc.dispatch(const SkillsOpenLinkRequested('https://youtu.be/euro'));
      await Future<void>.delayed(Duration.zero);
      expect(
        effects.whereType<SkillsOpenExternalUrlEffect>().single.uri.toString(),
        'https://youtu.be/euro',
      );

      // Delete removes skill
      bloc.dispatch(const SkillsDeleteConfirmed('k1'));
      await Future<void>.delayed(Duration.zero);
      expect(repo.currentSnapshot.skills.any((s) => s.id == 'k1'), isFalse);
    });
  });

  group('SkillsPage widget tests', () {
    testWidgets(
      'renders category groups, opens links, creates/edits/deletes with media on Desktop',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final repo = TeamDataRepositoryImpl();
        addTearDown(repo.dispose);
        await replaceItems(repo, TeamDataKey.skills, [
          SkillItem(
            id: 'k_init',
            category: '슈팅',
            name: '풀업 점퍼',
            desc: '드리블 후 정지 슛',
            links: const ['https://youtube.com/watch?v=pullup'],
            media: [
              MediaItem(
                type: 'image',
                name: 'form.png',
                bytes: _samplePngBytes,
              ),
            ],
          ),
        ]);

        final mediaRepo = _FakeMediaStorageRepository(
          pickedItems: [
            MediaItem(type: 'image', name: 'drill.png', bytes: _samplePngBytes),
          ],
        );

        Uri? launchedUri;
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
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SkillsPage(
                    onLaunchUrl: (uri) async => launchedUri = uri,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Category group & skill details
        expect(find.text('🏀 슈팅'), findsOneWidget);
        expect(find.text('풀업 점퍼'), findsOneWidget);

        // Tap reference link -> launches URL
        await tester.tap(find.text('https://youtube.com/watch?v=pullup'));
        await tester.pumpAndSettle();
        expect(launchedUri.toString(), 'https://youtube.com/watch?v=pullup');

        // Tap thumbnail -> opens lightbox
        await tester.tap(find.byType(Image).first);
        await tester.pumpAndSettle();
        expect(find.text('form.png'), findsOneWidget);
        await tester.tap(find.byTooltip('닫기'));
        await tester.pumpAndSettle();

        // Create a new skill with link + picked photo
        await tester.tap(find.byKey(const Key('btn-open-skill-modal')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('field-skill-category')),
          '드리블',
        );
        await tester.enterText(
          find.byKey(const Key('field-skill-name')),
          '헤지테이션',
        );
        await tester.enterText(
          find.byKey(const Key('field-skill-desc')),
          '리듬 변화로 수비 타이밍 뺏기',
        );
        await tester.tap(find.byKey(const Key('btn-pick-skill-media')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn-save-skill')));
        await tester.pumpAndSettle();

        expect(find.text('🏀 드리블'), findsOneWidget);
        expect(find.text('헤지테이션'), findsOneWidget);
        expect(mediaRepo.uploadCallCount, 1);

        // Delete initial skill
        await tester.tap(find.byKey(const Key('btn-delete-skill-k_init')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn-confirm-delete-skill')));
        await tester.pumpAndSettle();

        expect(find.text('풀업 점퍼'), findsNothing);
        expect(find.text('헤지테이션'), findsOneWidget);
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
      await replaceItems(repo, TeamDataKey.skills, const [
        SkillItem(
          id: 'm1',
          category: '팀 전술',
          name: '픽 앤 롤 핸들러 의사결정 연습',
          desc: '드랍 커버리지 / 스위치 / 헷지 대응 선택지',
          links: [
            'https://www.youtube.com/watch?v=very_long_url_for_mobile_overflow_check_1234567890',
          ],
        ),
      ]);

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<TeamDataRepository>.value(value: repo),
            RepositoryProvider<MediaStorageRepository>.value(
              value: _FakeMediaStorageRepository(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: Padding(padding: EdgeInsets.all(16), child: SkillsPage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('🏀 팀 전술'), findsOneWidget);
      expect(find.text('픽 앤 롤 핸들러 의사결정 연습'), findsOneWidget);
    });
  });
}
