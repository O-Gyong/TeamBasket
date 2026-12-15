import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/auth/auth_bloc.dart';
import 'package:team_basket/features/auth/auth_effect.dart';
import 'package:team_basket/features/auth/auth_state.dart';
import 'package:team_basket/features/auth/login_page.dart';
import 'package:material_ui/material_ui.dart';

/// 로그인 상태에 따라 스플래시 / 로그인 화면 / 앱 본문을 전환하는 게이트.
///
/// 상위에 [AuthBloc]이 제공되어야 하며, 인증 오류 스낵바도 여기서 표시합니다.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.builder});

  /// 로그인 완료 후 보여줄 화면 (로그인한 사용자를 받음).
  final Widget Function(BuildContext context, AuthUser user) builder;

  @override
  Widget build(BuildContext context) {
    return MviEffectListener<AuthBloc, AuthEffect>(
      onEffect: (context, effect) {
        switch (effect) {
          case AuthShowErrorEffect(:final message):
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(message)));
        }
      },
      child: BlocBuilder<AuthBloc, AuthState>(
        buildWhen: (prev, next) =>
            prev.status != next.status || prev.user?.uid != next.user?.uid,
        builder: (context, state) {
          return switch (state.status) {
            AuthStatus.unknown => const _AuthSplash(),
            AuthStatus.signedOut => const LoginPage(),
            AuthStatus.signedIn => switch (state.user) {
              final user? => builder(context, user),
              null => const _AuthSplash(),
            },
          };
        },
      ),
    );
  }
}

class _AuthSplash extends StatelessWidget {
  const _AuthSplash();

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Scaffold(
      key: const Key('auth-splash'),
      backgroundColor: c.bg,
      body: Center(child: CircularProgressIndicator(color: c.primary)),
    );
  }
}
