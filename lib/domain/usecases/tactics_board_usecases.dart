import 'dart:math' as math;

import 'package:team_basket/domain/entities/entities.dart';

/// 전술보드 조작 모드 3종 (`move` / `draw` / `erase`).
enum BoardToolMode { move, draw, erase }

/// 경로 그리기 선 종류 (`arrow` / `line`).
enum DrawLineTool {
  arrow('arrow', '화살표'),
  line('line', '일반');

  const DrawLineTool(this.value, this.label);

  final String value;
  final String label;
}

/// 원본 `index.html` 기준 경로 그리기 5색 팔레트.
const List<({String hex, String label})> kBoardRouteColors = [
  (hex: '#08541c', label: '초록색'),
  (hex: '#d32f2f', label: '빨간색'),
  (hex: '#1976d2', label: '파란색'),
  (hex: '#f57c00', label: '주황색'),
  (hex: '#262F40', label: '검정색'),
];

double _round2(double v) => double.parse(v.toStringAsFixed(2));

/// 화면 픽셀 좌표 `(dx, dy)`를 코트 퍼센트 좌표(`0~100`)로 변환합니다.
///
/// - 가로 모드: `x% = (dx / width) * 100`, `y% = (dy / height) * 100`
/// - 세로 모드(90도 반시계 회전): `x% = 100 - (dy / height) * 100`, `y% = (dx / width) * 100`
CourtPoint screenToCourtPercent({
  required double dx,
  required double dy,
  required double boardWidth,
  required double boardHeight,
  required bool isPortrait,
  double clampMin = 0,
  double clampMax = 100,
}) {
  if (boardWidth <= 0 || boardHeight <= 0) {
    return const CourtPoint(x: 50, y: 50);
  }

  final double rawX;
  final double rawY;
  if (isPortrait) {
    rawX = 100.0 - (dy / boardHeight) * 100.0;
    rawY = (dx / boardWidth) * 100.0;
  } else {
    rawX = (dx / boardWidth) * 100.0;
    rawY = (dy / boardHeight) * 100.0;
  }

  return CourtPoint(
    x: _round2(rawX.clamp(clampMin, clampMax)),
    y: _round2(rawY.clamp(clampMin, clampMax)),
  );
}

/// 코트 퍼센트 좌표(`0~100`)를 화면 픽셀 좌표 `(dx, dy)`로 역변환합니다.
({double dx, double dy}) courtPercentToScreen({
  required double xPercent,
  required double yPercent,
  required double boardWidth,
  required double boardHeight,
  required bool isPortrait,
}) {
  if (isPortrait) {
    return (
      dx: (yPercent / 100.0) * boardWidth,
      dy: ((100.0 - xPercent) / 100.0) * boardHeight,
    );
  }
  return (
    dx: (xPercent / 100.0) * boardWidth,
    dy: (yPercent / 100.0) * boardHeight,
  );
}

/// 하프 코트 ↔ 풀 코트 전환 시 토큰과 경로 좌표를 무손실 배수 변환(`* 2` / `/ 2`)합니다.
({List<TacticToken> tokens, List<TacticRoute> routes})
convertCourtViewCoordinates({
  required String fromView,
  required String toView,
  required List<TacticToken> tokens,
  required List<TacticRoute> routes,
}) {
  if (fromView == toView) {
    return (tokens: tokens, routes: routes);
  }

  final factor = (fromView == 'full' && toView == 'half') ? 2.0 : 0.5;

  final convertedTokens = tokens
      .map((t) => t.copyWith(x: _round2(t.x * factor)))
      .toList(growable: false);

  final convertedRoutes = routes
      .map(
        (r) => TacticRoute(
          points: r.points
              .map((p) => CourtPoint(x: _round2(p.x * factor), y: p.y))
              .toList(growable: false),
          color: r.color,
          tool: r.tool,
        ),
      )
      .toList(growable: false);

  return (tokens: convertedTokens, routes: convertedRoutes);
}

/// 점 `(px, py)`에서 선분 `(ax, ay)-(bx, by)`까지의 최단 유클리드 거리를 계산합니다.
double distancePointToSegment({
  required double px,
  required double py,
  required double ax,
  required double ay,
  required double bx,
  required double by,
}) {
  final abx = bx - ax;
  final aby = by - ay;
  final abLenSq = abx * abx + aby * aby;

  if (abLenSq <= 1e-9) {
    final dx = px - ax;
    final dy = py - ay;
    return math.sqrt(dx * dx + dy * dy);
  }

  final t = (((px - ax) * abx + (py - ay) * aby) / abLenSq).clamp(0.0, 1.0);
  final projX = ax + t * abx;
  final projY = ay + t * aby;
  final dx = px - projX;
  final dy = py - projY;
  return math.sqrt(dx * dx + dy * dy);
}

/// 지우개 모드에서 화면 탭 좌표 `(tapX, tapY)` 기준 반경(`hitRadiusPx`) 내에 닿은
/// 가장 위쪽(마지막) 경로의 인덱스를 반환합니다. 없으면 `-1`.
int findHitRouteIndex({
  required List<TacticRoute> routes,
  required double tapX,
  required double tapY,
  required double boardWidth,
  required double boardHeight,
  required bool isPortrait,
  double hitRadiusPx = 16.0,
}) {
  for (var i = routes.length - 1; i >= 0; i--) {
    final pts = routes[i].points;
    if (pts.length < 2) continue;

    for (var j = 0; j < pts.length - 1; j++) {
      final a = courtPercentToScreen(
        xPercent: pts[j].x,
        yPercent: pts[j].y,
        boardWidth: boardWidth,
        boardHeight: boardHeight,
        isPortrait: isPortrait,
      );
      final b = courtPercentToScreen(
        xPercent: pts[j + 1].x,
        yPercent: pts[j + 1].y,
        boardWidth: boardWidth,
        boardHeight: boardHeight,
        isPortrait: isPortrait,
      );

      final dist = distancePointToSegment(
        px: tapX,
        py: tapY,
        ax: a.dx,
        ay: a.dy,
        bx: b.dx,
        by: b.dy,
      );
      if (dist <= hitRadiusPx) {
        return i;
      }
    }
  }
  return -1;
}

/// 두 코트 퍼센트 좌표 사이의 거리가 그리기 임계값(`2.5%`)을 초과하는지 확인합니다.
bool exceedsDrawPointThreshold(
  CourtPoint a,
  CourtPoint b, {
  double threshold = 2.5,
}) {
  final dx = b.x - a.x;
  final dy = b.y - a.y;
  return math.sqrt(dx * dx + dy * dy) > threshold;
}
