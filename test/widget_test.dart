import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/core/theme/app_theme.dart';
import 'package:team_basket/core/theme/theme_controller.dart';
import 'package:team_basket/core/widgets/icf_badge.dart';
import 'package:team_basket/core/widgets/icf_card.dart';
import 'package:team_basket/core/widgets/link_input_list.dart';
import 'package:team_basket/core/widgets/media_preview_grid.dart';
import 'package:team_basket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Desktop (>= 900px) renders sidebar, tabs, date, and theme toggle',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final controller = ThemeController();
      await tester.pumpWidget(
        IcfApp(themeController: controller, today: DateTime(2026, 12, 3)),
      );

      expect(find.byKey(const Key('desktop-sidebar')), findsOneWidget);
      expect(find.byKey(const Key('mobile-bottom-nav')), findsNothing);
      expect(find.text('2026. 12. 03 (목)'), findsOneWidget);

      // Switch tab from sidebar
      await tester.tap(find.text('대회 일정'));
      await tester.pumpAndSettle();
      expect(find.text('대회 일정 관리'), findsWidgets);

      await tester.tap(find.text('팀 로스터'));
      await tester.pumpAndSettle();
      expect(find.text('목록 및 주요 포지션 관리'), findsWidgets);

      // Toggle theme
      expect(controller.isDark, isFalse);
      await tester.tap(find.byKey(const Key('btn-theme-toggle')));
      await tester.pumpAndSettle();
      expect(controller.isDark, isTrue);
    },
  );

  testWidgets(
    'Mobile (< 900px) renders 5-tab NavigationBar and More hub sub-navigation',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final controller = ThemeController();
      await tester.pumpWidget(
        IcfApp(themeController: controller, today: DateTime(2026, 12, 3)),
      );

      expect(find.byKey(const Key('mobile-bottom-nav')), findsOneWidget);
      expect(find.byKey(const Key('desktop-sidebar')), findsNothing);
      expect(find.byType(NavigationDestination), findsNWidgets(5));

      // Verify 5 concise mobile tab labels
      expect(find.text('홈'), findsOneWidget);
      expect(find.text('일정'), findsOneWidget);
      expect(find.text('전술'), findsOneWidget);
      expect(find.text('로스터'), findsOneWidget);
      expect(find.text('더보기'), findsOneWidget);

      // Switch to Tactics tab via bottom nav
      await tester.tap(find.text('전술'));
      await tester.pumpAndSettle();
      expect(find.text('포지션 배치와 상세 공격/수비 작전 수립'), findsWidgets);

      // Open More hub tab
      await tester.tap(find.text('더보기'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('more-menu-skills')), findsOneWidget);
      expect(find.byKey(const Key('more-menu-rules')), findsOneWidget);

      // Toggle dark mode from More settings card
      expect(controller.isDark, isFalse);
      await tester.tap(find.byKey(const Key('more-theme-switch')));
      await tester.pumpAndSettle();
      expect(controller.isDark, isTrue);

      // Navigate into Skills sub-tab from More
      await tester.tap(find.byKey(const Key('more-menu-skills')));
      await tester.pumpAndSettle();
      expect(find.text('농구 스킬관련 정리'), findsOneWidget);
      expect(find.byKey(const Key('btn-more-back')), findsOneWidget);

      // Bottom nav keeps '더보기' (index 4) selected while on Skills
      final navBarOnSkills = tester.widget<NavigationBar>(
        find.byKey(const Key('mobile-bottom-nav')),
      );
      expect(navBarOnSkills.selectedIndex, 4);

      // Back button returns to More hub
      await tester.tap(find.byKey(const Key('btn-more-back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('more-menu-rules')), findsOneWidget);

      // Navigate into Rules sub-tab and return by re-tapping '더보기' tab
      await tester.tap(find.byKey(const Key('more-menu-rules')));
      await tester.pumpAndSettle();
      expect(find.text('기본적인 농구 규정과 대회용 로컬 룰 요약'), findsOneWidget);

      await tester.tap(find.text('더보기'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('more-menu-skills')), findsOneWidget);
    },
  );

  testWidgets(
    'Common widgets: IcfCard, IcfBadge, LinkInputList, MediaPreviewGrid',
    (WidgetTester tester) async {
      var latestLinks = <String>[];
      int? removedIndex;

      // 1x1 transparent PNG bytes
      final pngBytes = Uint8List.fromList([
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

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const IcfCard(
                    highlighted: true,
                    child: IcfBadge(
                      label: 'D-Day 카운트다운',
                      variant: IcfBadgeVariant.accent,
                    ),
                  ),
                  const SizedBox(height: 12),
                  LinkInputList(
                    initialLinks: const ['https://youtube.com/watch?v=1'],
                    onChanged: (links) => latestLinks = links,
                  ),
                  const SizedBox(height: 12),
                  MediaPreviewGrid(
                    items: [
                      MediaPreviewItem(bytes: pngBytes, name: 'play.png'),
                    ],
                    onRemove: (idx) => removedIndex = idx,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('D-Day 카운트다운'), findsOneWidget);

      // Add second link input and type a URL
      await tester.tap(find.text('링크 추가'));
      await tester.pump();
      expect(find.byType(TextField), findsNWidgets(2));
      await tester.enterText(
        find.byType(TextField).last,
        'https://naver.com/map',
      );
      expect(latestLinks, [
        'https://youtube.com/watch?v=1',
        'https://naver.com/map',
      ]);

      // Tap thumbnail to open lightbox
      await tester.tap(find.byType(Image).first);
      await tester.pumpAndSettle();
      expect(find.text('play.png'), findsOneWidget);
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();

      // Tap remove icon on thumbnail
      await tester.tap(find.byIcon(Icons.close_rounded));
      expect(removedIndex, 0);
    },
  );
}
