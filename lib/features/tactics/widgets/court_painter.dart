import 'dart:math' as math;

import 'package:team_basket/domain/domain.dart';
import 'package:material_ui/material_ui.dart';

/// Hex 색상 문자열(`#08541c` 등)을 Flutter [Color]로 안전하게 변환합니다.
Color parseRouteHexColor(String hex) {
  final cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    final value = int.tryParse('FF$cleaned', radix: 16);
    if (value != null) return Color(value);
  }
  if (cleaned.length == 8) {
    final value = int.tryParse(cleaned, radix: 16);
    if (value != null) return Color(value);
  }
  return const Color(0xFF08541C);
}

/// 원본 `index.html #court-svg` 기하학(하프 `400x500` / 풀 `800x500`)을
/// 1:1로 렌더링하는 농구 코트 `CustomPainter`.
class CourtPainter extends CustomPainter {
  const CourtPainter({
    required this.courtView,
    required this.isPortrait,
    required this.isDark,
  });

  final String courtView;
  final bool isPortrait;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final isFull = courtView == 'full';
    final logicalW = isFull ? 800.0 : 400.0;
    const logicalH = 500.0;

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // 세로 모드: 반시계 90도 회전 (screenToCourtPercent / courtPercentToScreen과 1:1 일치)
    final double drawW;
    final double drawH;
    if (isPortrait) {
      canvas.translate(0, size.height);
      canvas.rotate(-math.pi / 2);
      drawW = size.height;
      drawH = size.width;
    } else {
      drawW = size.width;
      drawH = size.height;
    }

    final sx = drawW / logicalW;
    final sy = drawH / logicalH;

    // 1. 우드 코트 배경 + 은은한 마루 플랭크 라인
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? const [Color(0xFFDAB785), Color(0xFFC8A068)]
            : const [Color(0xFFF6DFB8), Color(0xFFECC994)],
      ).createShader(Rect.fromLTWH(0, 0, drawW, drawH));
    canvas.drawRect(Rect.fromLTWH(0, 0, drawW, drawH), bgPaint);

    final plankPaint = Paint()
      ..color = Colors.brown.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    const plankStep = 25.0;
    for (var y = plankStep; y < logicalH; y += plankStep) {
      canvas.drawLine(Offset(0, y * sy), Offset(drawW, y * sy), plankPaint);
    }

    // 2. 페인트 존(키) 은은한 채움
    final keyFillPaint = Paint()
      ..color = const Color(0xFFFF6B00).withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTRB(0, 185 * sy, 170 * sx, 315 * sy),
      keyFillPaint,
    );
    if (isFull) {
      canvas.drawRect(
        Rect.fromLTRB(630 * sx, 185 * sy, 800 * sx, 315 * sy),
        keyFillPaint,
      );
    }

    // 3. 코트 마킹 선 스타일
    final linePaint = Paint()
      ..color = const Color(0xFF262F40)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final boldLinePaint = Paint()
      ..color = const Color(0xFF262F40)
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke;

    final rimPaint = Paint()
      ..color = const Color(0xFFFF6B00)
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke;

    // 외곽 경계선
    canvas.drawRect(
      Rect.fromLTWH(1.5, 1.5, drawW - 3, drawH - 3),
      boldLinePaint,
    );

    // 센터 라인 및 센터 서클 (x = 400)
    canvas.drawLine(Offset(400 * sx, 0), Offset(400 * sx, 190 * sy), linePaint);
    canvas.drawLine(
      Offset(400 * sx, 310 * sy),
      Offset(400 * sx, 500 * sy),
      linePaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(400 * sx, 250 * sy),
        width: 120 * sx,
        height: 120 * sy,
      ),
      linePaint,
    );

    // 왼쪽 골대 & 페인트존 & 3점 라인
    _drawLeftBasketAndArc(canvas, sx, sy, linePaint, boldLinePaint, rimPaint);

    // 풀 코트일 때 오른쪽 골대 & 페인트존 & 3점 라인
    if (isFull) {
      _drawRightBasketAndArc(
        canvas,
        sx,
        sy,
        linePaint,
        boldLinePaint,
        rimPaint,
      );
    }

    canvas.restore();
  }

  void _drawLeftBasketAndArc(
    Canvas canvas,
    double sx,
    double sy,
    Paint linePaint,
    Paint boldLinePaint,
    Paint rimPaint,
  ) {
    // 페인트 존
    final keyPath = Path()
      ..moveTo(0, 185 * sy)
      ..lineTo(170 * sx, 185 * sy)
      ..lineTo(170 * sx, 315 * sy)
      ..lineTo(0, 315 * sy);
    canvas.drawPath(keyPath, linePaint);

    // 자유투 반원 (오른쪽 실선, 왼쪽 점선)
    final ftRect = Rect.fromCenter(
      center: Offset(170 * sx, 250 * sy),
      width: 100 * sx,
      height: 100 * sy,
    );
    canvas.drawArc(ftRect, -math.pi / 2, math.pi, false, linePaint);
    _drawDashedArc(canvas, ftRect, math.pi / 2, math.pi, linePaint);

    // 백보드 & 오렌지 림
    canvas.drawLine(
      Offset(5 * sx, 225 * sy),
      Offset(5 * sx, 275 * sy),
      boldLinePaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(15 * sx, 250 * sy),
        width: 16 * sx,
        height: 16 * sy,
      ),
      rimPaint,
    );

    // 3점 라인 (코너 직선 + 아크)
    canvas.drawLine(Offset(0, 30 * sy), Offset(52 * sx, 30 * sy), linePaint);
    canvas.drawLine(Offset(0, 470 * sy), Offset(52 * sx, 470 * sy), linePaint);

    const arcRadius = 225.0;
    const centerX = 52.0 - 46.8; // (52, 30)과 (52, 470)을 지나는 r=225 호 중심
    final halfAngle = math.asin(220.0 / arcRadius);
    final threePtRect = Rect.fromCenter(
      center: Offset(centerX * sx, 250 * sy),
      width: arcRadius * 2 * sx,
      height: arcRadius * 2 * sy,
    );
    canvas.drawArc(threePtRect, -halfAngle, halfAngle * 2, false, linePaint);
  }

  void _drawRightBasketAndArc(
    Canvas canvas,
    double sx,
    double sy,
    Paint linePaint,
    Paint boldLinePaint,
    Paint rimPaint,
  ) {
    final keyPath = Path()
      ..moveTo(800 * sx, 185 * sy)
      ..lineTo(630 * sx, 185 * sy)
      ..lineTo(630 * sx, 315 * sy)
      ..lineTo(800 * sx, 315 * sy);
    canvas.drawPath(keyPath, linePaint);

    final ftRect = Rect.fromCenter(
      center: Offset(630 * sx, 250 * sy),
      width: 100 * sx,
      height: 100 * sy,
    );
    canvas.drawArc(ftRect, math.pi / 2, math.pi, false, linePaint);
    _drawDashedArc(canvas, ftRect, -math.pi / 2, math.pi, linePaint);

    canvas.drawLine(
      Offset(795 * sx, 225 * sy),
      Offset(795 * sx, 275 * sy),
      boldLinePaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(785 * sx, 250 * sy),
        width: 16 * sx,
        height: 16 * sy,
      ),
      rimPaint,
    );

    canvas.drawLine(
      Offset(800 * sx, 30 * sy),
      Offset(748 * sx, 30 * sy),
      linePaint,
    );
    canvas.drawLine(
      Offset(800 * sx, 470 * sy),
      Offset(748 * sx, 470 * sy),
      linePaint,
    );

    const arcRadius = 225.0;
    const centerX = 748.0 + 46.8;
    final halfAngle = math.asin(220.0 / arcRadius);
    final threePtRect = Rect.fromCenter(
      center: Offset(centerX * sx, 250 * sy),
      width: arcRadius * 2 * sx,
      height: arcRadius * 2 * sy,
    );
    canvas.drawArc(
      threePtRect,
      math.pi - halfAngle,
      halfAngle * 2,
      false,
      linePaint,
    );
  }

  void _drawDashedArc(
    Canvas canvas,
    Rect rect,
    double startAngle,
    double sweepAngle,
    Paint paint,
  ) {
    const segments = 12;
    final step = sweepAngle / segments;
    for (var i = 0; i < segments; i += 2) {
      canvas.drawArc(rect, startAngle + step * i, step * 0.8, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CourtPainter oldDelegate) {
    return oldDelegate.courtView != courtView ||
        oldDelegate.isPortrait != isPortrait ||
        oldDelegate.isDark != isDark;
  }
}

/// 전술 이동 경로(화살표/일반 선)와 그리기 미리보기를 렌더링하는 `CustomPainter`.
class RoutesPainter extends CustomPainter {
  const RoutesPainter({
    required this.routes,
    required this.activeRoute,
    required this.isPortrait,
  });

  final List<TacticRoute> routes;
  final TacticRoute? activeRoute;
  final bool isPortrait;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    for (final route in routes) {
      _drawRoute(canvas, size, route, isPreview: false);
    }
    if (activeRoute != null) {
      _drawRoute(canvas, size, activeRoute!, isPreview: true);
    }

    canvas.restore();
  }

  void _drawRoute(
    Canvas canvas,
    Size size,
    TacticRoute route, {
    required bool isPreview,
  }) {
    if (route.points.length < 2) return;

    final color = parseRouteHexColor(route.color)
        .withValues(alpha: isPreview ? 0.6 : 1.0);
    final strokePaint = Paint()
      ..color = color
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final offsets = <Offset>[
      for (final p in route.points)
        () {
          final pos = courtPercentToScreen(
            xPercent: p.x,
            yPercent: p.y,
            boardWidth: size.width,
            boardHeight: size.height,
            isPortrait: isPortrait,
          );
          return Offset(pos.dx, pos.dy);
        }(),
    ];

    final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (var i = 1; i < offsets.length; i++) {
      path.lineTo(offsets[i].dx, offsets[i].dy);
    }
    canvas.drawPath(path, strokePaint);

    if (route.tool == 'arrow') {
      _drawArrowhead(canvas, offsets, color);
    }
  }

  void _drawArrowhead(Canvas canvas, List<Offset> offsets, Color color) {
    final tip = offsets.last;
    Offset prev = offsets[offsets.length - 2];
    for (var i = offsets.length - 2; i >= 0; i--) {
      if ((tip - offsets[i]).distance >= 4.0) {
        prev = offsets[i];
        break;
      }
    }

    final angle = math.atan2(tip.dy - prev.dy, tip.dx - prev.dx);
    const arrowLen = 13.0;
    const arrowAngle = 0.52; // ~30 degrees

    final p1 = Offset(
      tip.dx - arrowLen * math.cos(angle - arrowAngle),
      tip.dy - arrowLen * math.sin(angle - arrowAngle),
    );
    final p2 = Offset(
      tip.dx - arrowLen * math.cos(angle + arrowAngle),
      tip.dy - arrowLen * math.sin(angle + arrowAngle),
    );

    final headPath = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();

    canvas.drawPath(
      headPath,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant RoutesPainter oldDelegate) {
    return oldDelegate.routes != routes ||
        oldDelegate.activeRoute != activeRoute ||
        oldDelegate.isPortrait != isPortrait;
  }
}
