import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/auth/auth_effect.dart';
import 'package:team_basket/features/auth/auth_intent.dart';
import 'package:team_basket/features/auth/auth_state.dart';

/// 앱 전역 인증 MVI Bloc (Domain [AuthRepository]만 의존).
class AuthBloc extends MviBloc<AuthIntent, AuthState, AuthEffect> {
  AuthBloc({required this._repository}) : super(const AuthState()) {
    on<AuthStarted>(_onStarted);
    on<AuthUserChanged>(_onUserChanged);
    on<AuthSignInRequested>(_onSignInRequested);
    on<AuthSignOutRequested>(_onSignOutRequested);
  }

  final AuthRepository _repository;
  StreamSubscription<AuthUser?>? _subscription;

  Future<void> _onStarted(AuthStarted event, Emitter<AuthState> emit) async {
    final current = _repository.currentUser;
    if (current != null) {
      emit(state.copyWith(status: AuthStatus.signedIn, user: current));
    }
    await _subscription?.cancel();
    _subscription = _repository.authStateChanges().listen((user) {
      if (!isClosed) dispatch(AuthUserChanged(user));
    });
  }

  void _onUserChanged(AuthUserChanged event, Emitter<AuthState> emit) {
    final user = event.user;
    emit(
      user == null
          ? state.copyWith(
              status: AuthStatus.signedOut,
              clearUser: true,
              isSigningOut: false,
            )
          : state.copyWith(status: AuthStatus.signedIn, user: user),
    );
  }

  Future<void> _onSignInRequested(
    AuthSignInRequested event,
    Emitter<AuthState> emit,
  ) async {
    if (state.isBusy) return;
    emit(state.copyWith(pendingProvider: event.provider));
    try {
      await _repository.signIn(event.provider);
    } on AuthCancelledException {
      // 사용자가 직접 취소한 경우 조용히 무시합니다.
    } on AuthFailureException catch (e) {
      emitEffect(AuthShowErrorEffect(e.message));
    } catch (e) {
      emitEffect(
        AuthShowErrorEffect('${event.provider.label} 로그인에 실패했습니다: $e'),
      );
    } finally {
      if (!emit.isDone) emit(state.copyWith(clearPendingProvider: true));
    }
  }

  Future<void> _onSignOutRequested(
    AuthSignOutRequested event,
    Emitter<AuthState> emit,
  ) async {
    if (state.isBusy) return;
    emit(state.copyWith(isSigningOut: true));
    try {
      await _repository.signOut();
    } catch (e) {
      emitEffect(AuthShowErrorEffect('로그아웃에 실패했습니다: $e'));
    } finally {
      if (!emit.isDone) emit(state.copyWith(isSigningOut: false));
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
