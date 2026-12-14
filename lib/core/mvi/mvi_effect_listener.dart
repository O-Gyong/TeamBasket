import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// [MviBloc.effects] 스트림을 구독해 일회성 사이드 이펙트를 처리하는 위젯.
class MviEffectListener<B extends MviBloc<dynamic, dynamic, E>, E>
    extends StatefulWidget {
  const MviEffectListener({
    super.key,
    required this.onEffect,
    required this.child,
    this.bloc,
  });

  final void Function(BuildContext context, E effect) onEffect;
  final Widget child;
  final B? bloc;

  @override
  State<MviEffectListener<B, E>> createState() =>
      _MviEffectListenerState<B, E>();
}

class _MviEffectListenerState<B extends MviBloc<dynamic, dynamic, E>, E>
    extends State<MviEffectListener<B, E>> {
  StreamSubscription<E>? _subscription;
  B? _resolvedBloc;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextBloc = widget.bloc ?? context.read<B>();
    if (_resolvedBloc != nextBloc) {
      _subscribe(nextBloc);
    }
  }

  @override
  void didUpdateWidget(covariant MviEffectListener<B, E> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextBloc = widget.bloc ?? context.read<B>();
    if (_resolvedBloc != nextBloc) {
      _subscribe(nextBloc);
    }
  }

  void _subscribe(B bloc) {
    _subscription?.cancel();
    _resolvedBloc = bloc;
    _subscription = bloc.effects.listen((effect) {
      if (!mounted) return;
      widget.onEffect(context, effect);
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
