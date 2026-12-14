import 'package:team_basket/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

enum IcfBadgeVariant { accent, cyan, success, danger, neutral }

/// ICF 디자인 시스템 공통 배지 위젯 (`badge-accent`, `badge-cyan`, `badge-success`, `badge-danger`).
class IcfBadge extends StatelessWidget {
  const IcfBadge({
    super.key,
    required this.label,
    this.variant = IcfBadgeVariant.accent,
    this.icon,
  });

  final String label;
  final IcfBadgeVariant variant;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    final (bg, fg) = switch (variant) {
      IcfBadgeVariant.accent => (c.primaryLight, c.primary),
      IcfBadgeVariant.cyan => (c.secondaryLight, c.secondary),
      IcfBadgeVariant.success => (c.successLight, c.success),
      IcfBadgeVariant.danger => (c.dangerLight, c.danger),
      IcfBadgeVariant.neutral => (c.surfaceHover, c.textSecondary),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}
