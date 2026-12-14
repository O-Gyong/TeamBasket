import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/tactics/tactics_bloc.dart';
import 'package:team_basket/features/tactics/tactics_intent.dart';
import 'package:team_basket/features/tactics/tactics_state.dart';
import 'package:team_basket/features/tactics/widgets/court_painter.dart';
import 'package:material_ui/material_ui.dart';

/// 인터랙티브 전술보드 캔버스 + 플로팅 툴바 + 그리기 옵션 + 뷰 설정 + 구역 서랍 위젯.
///
/// 일반 탭 모드와 전체화면 모드([TacticsFullscreenDialog])에서 동일한 위젯을 재사용합니다.
class TacticsBoardWidget extends StatefulWidget {
  const TacticsBoardWidget({
    super.key,
    required this.state,
    this.isFullscreen = false,
    this.onToggleFullscreen,
    this.onInteractingChanged,
  });

  final TacticsState state;
  final bool isFullscreen;
  final VoidCallback? onToggleFullscreen;
  final ValueChanged<bool>? onInteractingChanged;

  @override
  State<TacticsBoardWidget> createState() => _TacticsBoardWidgetState();
}

class _TacticsBoardWidgetState extends State<TacticsBoardWidget> {
  String? _draggingTokenId;

  double get _courtAspectRatio {
    final isFull = widget.state.courtView == 'full';
    if (widget.state.isPortrait) {
      return isFull ? (500.0 / 800.0) : (500.0 / 400.0);
    }
    return isFull ? (800.0 / 500.0) : (400.0 / 500.0);
  }

  MouseCursor get _boardCursor {
    return switch (widget.state.toolMode) {
      BoardToolMode.move =>
        _draggingTokenId != null
            ? SystemMouseCursors.grabbing
            : SystemMouseCursors.grab,
      BoardToolMode.draw => SystemMouseCursors.precise,
      BoardToolMode.erase => SystemMouseCursors.click,
    };
  }

  String? _hitTestToken(Offset localPos, Size boardSize) {
    final tokens = widget.state.tokens;
    const hitRadius = 26.0;
    for (var i = tokens.length - 1; i >= 0; i--) {
      final t = tokens[i];
      if (t.x < -3 || t.x > 103) continue;
      final screen = courtPercentToScreen(
        xPercent: t.x,
        yPercent: t.y,
        boardWidth: boardSize.width,
        boardHeight: boardSize.height,
        isPortrait: widget.state.isPortrait,
      );
      final dist = math.sqrt(
        math.pow(localPos.dx - screen.dx, 2) +
            math.pow(localPos.dy - screen.dy, 2),
      );
      if (dist <= hitRadius) {
        return t.id;
      }
    }
    return null;
  }

  void _handleEraseAt(Offset localPos, Size boardSize, TacticsBloc bloc) {
    final hitIdx = findHitRouteIndex(
      routes: widget.state.routes,
      tapX: localPos.dx,
      tapY: localPos.dy,
      boardWidth: boardSize.width,
      boardHeight: boardSize.height,
      isPortrait: widget.state.isPortrait,
      hitRadiusPx: 16.0,
    );
    if (hitIdx != -1) {
      bloc.dispatch(TacticsRouteErasedAt(hitIdx));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final bloc = context.read<TacticsBloc>();
    final state = widget.state;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wideZones = constraints.maxWidth >= 820 && !widget.isFullscreen;

        final zonesDrawer = _CourtZonesDrawer(
          onClose: () => bloc.dispatch(const TacticsZonesDrawerToggled()),
        );

        final boardArea = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: widget.isFullscreen
              ? MainAxisSize.max
              : MainAxisSize.min,
          children: [
            _TopFloatingToolbar(
              state: state,
              isFullscreen: widget.isFullscreen,
              onToggleFullscreen: widget.onToggleFullscreen,
            ),
            if (state.showDrawToolbar) ...[
              const SizedBox(height: 10),
              _DrawOptionsToolbar(state: state),
            ],
            if (state.showSettingsPanel) ...[
              const SizedBox(height: 10),
              _ViewSettingsPanel(state: state),
            ],
            const SizedBox(height: 12),
            if (widget.isFullscreen)
              Expanded(child: Center(child: _buildInteractiveCourt(c, bloc)))
            else
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: state.courtView == 'full' ? 880 : 560,
                    maxHeight: 620,
                  ),
                  child: _buildInteractiveCourt(c, bloc),
                ),
              ),
          ],
        );

        if (state.showZonesDrawer && wideZones) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 260, child: zonesDrawer),
              const SizedBox(width: 14),
              Expanded(child: boardArea),
            ],
          );
        }

        if (state.showZonesDrawer) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: widget.isFullscreen
                ? MainAxisSize.max
                : MainAxisSize.min,
            children: [
              zonesDrawer,
              const SizedBox(height: 12),
              if (widget.isFullscreen)
                Expanded(child: boardArea)
              else
                boardArea,
            ],
          );
        }

        return boardArea;
      },
    );
  }

  Widget _buildInteractiveCourt(IcfColors c, TacticsBloc bloc) {
    final state = widget.state;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AspectRatio(
      aspectRatio: _courtAspectRatio,
      child: LayoutBuilder(
        builder: (context, courtConstraints) {
          final boardSize = Size(
            courtConstraints.maxWidth,
            courtConstraints.maxHeight,
          );
          final tokenSize = (boardSize.shortestSide * 0.088).clamp(24.0, 38.0);

          return MouseRegion(
            cursor: _boardCursor,
            child: GestureDetector(
              key: const Key('tactics-court-surface'),
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                if (state.toolMode == BoardToolMode.erase) {
                  _handleEraseAt(details.localPosition, boardSize, bloc);
                }
              },
              onPanStart: (details) {
                widget.onInteractingChanged?.call(true);
                final localPos = details.localPosition;

                switch (state.toolMode) {
                  case BoardToolMode.move:
                    final hitId = _hitTestToken(localPos, boardSize);
                    setState(() => _draggingTokenId = hitId);
                  case BoardToolMode.draw:
                    final pt = screenToCourtPercent(
                      dx: localPos.dx,
                      dy: localPos.dy,
                      boardWidth: boardSize.width,
                      boardHeight: boardSize.height,
                      isPortrait: state.isPortrait,
                    );
                    bloc.dispatch(TacticsDrawStarted(pt));
                  case BoardToolMode.erase:
                    _handleEraseAt(localPos, boardSize, bloc);
                }
              },
              onPanUpdate: (details) {
                final localPos = details.localPosition;

                switch (state.toolMode) {
                  case BoardToolMode.move:
                    if (_draggingTokenId == null) return;
                    final pt = screenToCourtPercent(
                      dx: localPos.dx,
                      dy: localPos.dy,
                      boardWidth: boardSize.width,
                      boardHeight: boardSize.height,
                      isPortrait: state.isPortrait,
                      clampMin: 2.0,
                      clampMax: 98.0,
                    );
                    bloc.dispatch(
                      TacticsTokenMoved(
                        tokenId: _draggingTokenId!,
                        x: pt.x,
                        y: pt.y,
                      ),
                    );
                  case BoardToolMode.draw:
                    final pt = screenToCourtPercent(
                      dx: localPos.dx,
                      dy: localPos.dy,
                      boardWidth: boardSize.width,
                      boardHeight: boardSize.height,
                      isPortrait: state.isPortrait,
                    );
                    bloc.dispatch(TacticsDrawUpdated(pt));
                  case BoardToolMode.erase:
                    _handleEraseAt(localPos, boardSize, bloc);
                }
              },
              onPanEnd: (_) {
                widget.onInteractingChanged?.call(false);
                if (state.toolMode == BoardToolMode.draw) {
                  bloc.dispatch(const TacticsDrawEnded());
                }
                if (_draggingTokenId != null) {
                  setState(() => _draggingTokenId = null);
                }
              },
              onPanCancel: () {
                widget.onInteractingChanged?.call(false);
                if (state.toolMode == BoardToolMode.draw) {
                  bloc.dispatch(const TacticsDrawEnded());
                }
                if (_draggingTokenId != null) {
                  setState(() => _draggingTokenId = null);
                }
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: state.toolMode == BoardToolMode.draw
                          ? c.primary
                          : c.borderStrong,
                      width: state.toolMode == BoardToolMode.draw ? 2 : 1.2,
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(
                        painter: CourtPainter(
                          courtView: state.courtView,
                          isPortrait: state.isPortrait,
                          isDark: isDark,
                        ),
                      ),
                      CustomPaint(
                        painter: RoutesPainter(
                          routes: state.routes,
                          activeRoute: state.activeRoute,
                          isPortrait: state.isPortrait,
                        ),
                      ),
                      for (final token in state.tokens)
                        if (token.x >= -3 && token.x <= 103)
                          _buildPositionedToken(
                            token: token,
                            boardSize: boardSize,
                            tokenSize: tokenSize,
                            isPortrait: state.isPortrait,
                            isDragging: _draggingTokenId == token.id,
                          ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPositionedToken({
    required TacticToken token,
    required Size boardSize,
    required double tokenSize,
    required bool isPortrait,
    required bool isDragging,
  }) {
    final screen = courtPercentToScreen(
      xPercent: token.x,
      yPercent: token.y,
      boardWidth: boardSize.width,
      boardHeight: boardSize.height,
      isPortrait: isPortrait,
    );

    final isBall = token.type == 'ball';
    final isOffense = token.type == 'offense';
    final bgColor = isBall
        ? Colors.white
        : (isOffense ? const Color(0xFFFF6B00) : const Color(0xFF0EA5C4));

    return Positioned(
      key: Key('board-token-${token.id}'),
      left: screen.dx - tokenSize / 2,
      top: screen.dy - tokenSize / 2,
      width: tokenSize,
      height: tokenSize,
      child: IgnorePointer(
        child: AnimatedScale(
          duration: const Duration(milliseconds: 100),
          scale: isDragging ? 1.18 : 1.0,
          child: Container(
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
              border: Border.all(
                color: isBall ? const Color(0xFFFF6B00) : Colors.white,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: isDragging ? 0.36 : 0.24,
                  ),
                  blurRadius: isDragging ? 10 : 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              child: Text(
                token.label,
                style: TextStyle(
                  fontSize: isBall ? tokenSize * 0.56 : tokenSize * 0.48,
                  fontWeight: FontWeight.w800,
                  color: isBall ? null : Colors.white,
                  height: 1.0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopFloatingToolbar extends StatelessWidget {
  const _TopFloatingToolbar({
    required this.state,
    required this.isFullscreen,
    this.onToggleFullscreen,
  });

  final TacticsState state;
  final bool isFullscreen;
  final VoidCallback? onToggleFullscreen;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final bloc = context.read<TacticsBloc>();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: c.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.borderStrong),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ModeChip(
                  chipKey: const Key('mode-move'),
                  label: '이동',
                  icon: Icons.open_with_rounded,
                  selected: state.toolMode == BoardToolMode.move,
                  onTap: () => bloc.dispatch(
                    const TacticsToolModeSelected(BoardToolMode.move),
                  ),
                ),
                const SizedBox(width: 4),
                _ModeChip(
                  chipKey: const Key('mode-draw'),
                  label: '그리기',
                  icon: Icons.edit_rounded,
                  selected: state.toolMode == BoardToolMode.draw,
                  onTap: () => bloc.dispatch(
                    const TacticsToolModeSelected(BoardToolMode.draw),
                  ),
                ),
                const SizedBox(width: 4),
                _ModeChip(
                  chipKey: const Key('mode-erase'),
                  label: '지우개',
                  icon: Icons.auto_fix_normal_rounded,
                  selected: state.toolMode == BoardToolMode.erase,
                  onTap: () => bloc.dispatch(
                    const TacticsToolModeSelected(BoardToolMode.erase),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _ToolbarIconButton(
            buttonKey: const Key('btn-board-zones-toggle'),
            tooltip: '코트 구역 명칭',
            icon: Icons.map_outlined,
            active: state.showZonesDrawer,
            onTap: () => bloc.dispatch(const TacticsZonesDrawerToggled()),
          ),
          const SizedBox(width: 6),
          _ToolbarIconButton(
            buttonKey: const Key('btn-board-settings-toggle'),
            tooltip: '뷰 설정',
            icon: Icons.settings_outlined,
            active: state.showSettingsPanel,
            onTap: () => bloc.dispatch(const TacticsSettingsPanelToggled()),
          ),
          if (onToggleFullscreen != null) ...[
            const SizedBox(width: 6),
            _ToolbarIconButton(
              buttonKey: const Key('btn-board-fullscreen'),
              tooltip: isFullscreen ? '전체화면 닫기' : '전체화면',
              icon: isFullscreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
              active: isFullscreen,
              onTap: onToggleFullscreen!,
            ),
          ],
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.chipKey,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final Key chipKey;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: chipKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            gradient: selected ? c.primaryGradient : null,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? Colors.white : c.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarIconButton extends StatelessWidget {
  const _ToolbarIconButton({
    required this.buttonKey,
    required this.tooltip,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final Key buttonKey;
  final String tooltip;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? c.primaryLight : c.bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: buttonKey,
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: active ? c.primary : c.borderStrong),
            ),
            child: Icon(
              icon,
              size: 19,
              color: active ? c.primary : c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _DrawOptionsToolbar extends StatelessWidget {
  const _DrawOptionsToolbar({required this.state});

  final TacticsState state;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final bloc = context.read<TacticsBloc>();

    return Container(
      key: const Key('draw-toolbar'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.borderStrong),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '선',
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: c.textSecondary),
              ),
              const SizedBox(width: 8),
              for (final tool in DrawLineTool.values) ...[
                ChoiceChip(
                  key: Key('tool-${tool.value}'),
                  label: Text(tool.label),
                  selected: state.drawTool == tool,
                  onSelected: (_) =>
                      bloc.dispatch(TacticsDrawToolSelected(tool)),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '색',
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: c.textSecondary),
              ),
              const SizedBox(width: 8),
              for (final colorItem in kBoardRouteColors) ...[
                Tooltip(
                  message: colorItem.label,
                  child: GestureDetector(
                    key: Key('color-${colorItem.hex}'),
                    onTap: () =>
                        bloc.dispatch(TacticsDrawColorSelected(colorItem.hex)),
                    child: Container(
                      width: 26,
                      height: 26,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: parseRouteHexColor(colorItem.hex),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: state.drawColorHex == colorItem.hex
                              ? c.primary
                              : Colors.white,
                          width: state.drawColorHex == colorItem.hex ? 3 : 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          IconButton(
            tooltip: '그리기 옵션 숨기기',
            visualDensity: VisualDensity.compact,
            onPressed: () => bloc.dispatch(const TacticsDrawToolbarHidden()),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

class _ViewSettingsPanel extends StatelessWidget {
  const _ViewSettingsPanel({required this.state});

  final TacticsState state;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final bloc = context.read<TacticsBloc>();

    return Container(
      key: const Key('board-settings-panel'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.borderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '뷰 설정',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: '닫기',
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    bloc.dispatch(const TacticsSettingsPanelToggled()),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                key: const Key('court-half'),
                label: const Text('하프 코트'),
                selected: state.courtView == 'half',
                onSelected: (_) =>
                    bloc.dispatch(const TacticsCourtViewChanged('half')),
              ),
              ChoiceChip(
                key: const Key('court-full'),
                label: const Text('풀 코트'),
                selected: state.courtView == 'full',
                onSelected: (_) =>
                    bloc.dispatch(const TacticsCourtViewChanged('full')),
              ),
              OutlinedButton.icon(
                key: const Key('btn-toggle-rotation'),
                onPressed: () => bloc.dispatch(const TacticsPortraitToggled()),
                icon: const Icon(Icons.screen_rotation_outlined, size: 16),
                label: Text(state.isPortrait ? '가로 보기 전환' : '세로 보기 전환'),
              ),
              OutlinedButton.icon(
                key: const Key('btn-reset-board-tokens'),
                onPressed: () => bloc.dispatch(const TacticsTokensReset()),
                icon: const Icon(Icons.restart_alt_rounded, size: 16),
                label: const Text('토큰 초기화'),
              ),
              OutlinedButton.icon(
                key: const Key('btn-reset-routes'),
                onPressed: () => bloc.dispatch(const TacticsRoutesCleared()),
                icon: const Icon(Icons.layers_clear_outlined, size: 16),
                label: const Text('경로 지우기'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _LegendDot(color: const Color(0xFFFF6B00), label: '공격 (1~5)'),
              _LegendDot(color: const Color(0xFF0EA5C4), label: '수비 (1~5)'),
              Text('🏀 볼', style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _CourtZonesDrawer extends StatelessWidget {
  const _CourtZonesDrawer({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return Container(
      key: const Key('board-zones-drawer'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.borderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '🗺️ 코트 구역 명칭',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: '서랍 닫기',
                visualDensity: VisualDensity.compact,
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.asset(
              'assets/images/court-zones.png',
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Padding(
                padding: EdgeInsets.all(16),
                child: Text('코트 구역 안내 이미지를 불러올 수 없습니다.'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 전술보드 전체화면 다이얼로그.
class TacticsFullscreenDialog extends StatelessWidget {
  const TacticsFullscreenDialog({super.key, required this.bloc});

  final TacticsBloc bloc;

  static Future<void> show(BuildContext context, TacticsBloc bloc) {
    return showDialog<void>(
      context: context,
      builder: (_) => TacticsFullscreenDialog(bloc: bloc),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return BlocProvider<TacticsBloc>.value(
      value: bloc,
      child: Dialog.fullscreen(
        backgroundColor: c.surfaceSolid,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: BlocBuilder<TacticsBloc, TacticsState>(
              builder: (context, state) {
                return TacticsBoardWidget(
                  state: state,
                  isFullscreen: true,
                  onToggleFullscreen: () => Navigator.of(context).pop(),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
