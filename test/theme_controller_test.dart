import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/core/layout/responsive_shell.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/theme/theme_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ThemeController', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('defaults to light mode and persists toggle to SharedPreferences', () async {
      final prefs = await SharedPreferences.getInstance();
      final controller = ThemeController();

      await controller.load(prefs);
      expect(controller.themeMode, ThemeMode.light);
      expect(controller.isDark, isFalse);

      await controller.toggle(prefs);
      expect(controller.themeMode, ThemeMode.dark);
      expect(controller.isDark, isTrue);
      expect(prefs.getString(ThemeController.storageKey), 'dark');

      // New controller instance restores persisted dark mode.
      final restored = ThemeController();
      await restored.load(prefs);
      expect(restored.themeMode, ThemeMode.dark);

      await restored.toggle(prefs);
      expect(restored.themeMode, ThemeMode.light);
      expect(prefs.getString(ThemeController.storageKey), 'light');
    });
  });

  group('Design tokens & date formatting', () {
    test('matches legacy primary and secondary colors', () {
      expect(IcfColors.light.primary, const Color(0xFFFF6B00));
      expect(IcfColors.light.secondary, const Color(0xFF0EA5C4));
      expect(IcfColors.light.bg, const Color(0xFFF5F6F8));
      expect(IcfColors.dark.bg, const Color(0xFF07090F));
      expect(IcfColors.dark.secondary, const Color(0xFF22D3EE));
    });

    test('formats Korean date with weekday', () {
      expect(formatKoreanDate(DateTime(2026, 12, 3)), '2026. 12. 03 (목)');
      expect(formatKoreanDate(DateTime(2026, 6, 21)), '2026. 06. 21 (일)');
    });
  });
}
