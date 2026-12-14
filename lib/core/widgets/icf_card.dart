import 'package:team_basket/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// ICF 디자인 시스템 공통 카드 위젯 (둥근 22px 모서리, 테두리, 소프트 그림자).
class IcfCard extends StatelessWidget {
  const IcfCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.highlighted = false,
    this.leftAccentColor,
    this.gradient,
    this.borderRadius = 22,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool highlighted;
  final Color? leftAccentColor;
  final Gradient? gradient;
  final double borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final radius = BorderRadius.circular(borderRadius);

    final borderColor = highlighted
        ? c.primary.withValues(alpha: 0.35)
        : c.border;

    Widget content = Padding(padding: padding, child: child);

    if (leftAccentColor != null) {
      content = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: leftAccentColor),
            Expanded(child: content),
          ],
        ),
      );
    }

    if (onTap != null) {
      content = InkWell(
        onTap: onTap,
        borderRadius: radius,
        hoverColor: c.surfaceHover.withValues(alpha: 0.5),
        child: content,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? c.surface : null,
        gradient: gradient,
        borderRadius: radius,
        border: Border.all(
          color: borderColor,
          width: highlighted ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: highlighted
                ? c.primary.withValues(alpha: 0.10)
                : c.shadowColor,
            blurRadius: highlighted ? 22 : 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(type: MaterialType.transparency, child: content),
      ),
    );
  }
}

/// 데이터가 비어 있을 때 표시하는 공통 빈 상태 위젯.
class IcfEmptyState extends StatelessWidget {
  const IcfEmptyState({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
  });

  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: c.textMuted),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: c.textSecondary),
            ),
            if (action != null) ...[
              const SizedBox(height: 14),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
