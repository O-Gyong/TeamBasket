import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/domain.dart';

/// 로그인 상태.
enum AuthStatus {
  /// 저장된 세션 확인 중 (앱 시작 직후).
  unknown,
  signedOut,
  signedIn,
}

/// 앱 전역 인증 MVI 단일 불변 UI 상태.
class AuthState extends Equatable {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.pendingProvider,
    this.isSigningOut = false,
  });

  final AuthStatus status;
  final AuthUser? user;

  /// 로그인 진행 중인 제공자 (버튼 로딩 표시용).
  final SocialProvider? pendingProvider;
  final bool isSigningOut;

  bool get isBusy => pendingProvider != null || isSigningOut;

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    bool clearUser = false,
    SocialProvider? pendingProvider,
    bool clearPendingProvider = false,
    bool? isSigningOut,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      pendingProvider: clearPendingProvider
          ? null
          : (pendingProvider ?? this.pendingProvider),
      isSigningOut: isSigningOut ?? this.isSigningOut,
    );
  }

  @override
  List<Object?> get props => [status, user, pendingProvider, isSigningOut];
}
