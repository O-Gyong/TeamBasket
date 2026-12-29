import 'package:team_basket/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// 팀바스켓 앱 로고. 라이트 모드는 주황 배경, 다크 모드는 검은 배경 버전을 표시합니다.
///
/// 벡터 원본: `docs/brand/logo-light.svg`, `docs/brand/logo-dark.svg`.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, required this.size, required this.borderRadius});

  static const String lightAsset = 'assets/images/logo-light.png';
  static const String darkAsset = 'assets/images/logo-dark.png';

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.asset(
        isDark ? darkAsset : lightAsset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, _, _) => Icon(
          Icons.sports_basketball_rounded,
          size: size,
          color: context.icfColors.primary,
        ),
      ),
    );
  }
}
