import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/auth/auth_bloc.dart';
import 'package:team_basket/features/auth/auth_intent.dart';
import 'package:team_basket/features/auth/auth_state.dart';
import 'package:material_ui/material_ui.dart';

/// 소셜 로그인 화면 (구글 · 카카오 · 네이버).
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      key: const Key('login-page'),
      backgroundColor: c.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: BlocBuilder<AuthBloc, AuthState>(
                builder: (context, state) {
                  final bloc = context.read<AuthBloc>();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.asset(
                            'assets/images/icf-logo.png',
                            width: 88,
                            height: 88,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.sports_basketball_rounded,
                              size: 80,
                              color: c.primary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        '팀바스켓',
                        textAlign: TextAlign.center,
                        style: textTheme.headlineSmall?.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '팀원 계정으로 로그인하고 일정·전술·로스터를 함께 관리하세요.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 36),
                      for (final provider in SocialProvider.values) ...[
                        _SocialLoginButton(
                          provider: provider,
                          loading: state.pendingProvider == provider,
                          enabled: !state.isBusy,
                          onPressed: () =>
                              bloc.dispatch(AuthSignInRequested(provider)),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 제공자별 브랜드 컬러를 적용한 로그인 버튼.
class _SocialLoginButton extends StatelessWidget {
  const _SocialLoginButton({
    required this.provider,
    required this.loading,
    required this.enabled,
    required this.onPressed,
  });

  final SocialProvider provider;
  final bool loading;
  final bool enabled;
  final VoidCallback onPressed;

  static const _kakaoYellow = Color(0xFFFEE500);
  static const _naverGreen = Color(0xFF03C75A);

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    final (
      Color bg,
      Color fg,
      BorderSide side,
      Widget mark,
      String label,
    ) = switch (provider) {
      SocialProvider.google => (
        Colors.white,
        const Color(0xFF1F1F1F),
        const BorderSide(color: Color(0xFFDADCE0)),
        const _LetterMark(letter: 'G', color: Color(0xFF4285F4)),
        '구글로 로그인',
      ),
      SocialProvider.kakao => (
        _kakaoYellow,
        const Color(0xD9000000),
        BorderSide.none,
        const Icon(Icons.chat_bubble_rounded, size: 18, color: Colors.black),
        '카카오 로그인',
      ),
      SocialProvider.naver => (
        _naverGreen,
        Colors.white,
        BorderSide.none,
        const _LetterMark(letter: 'N', color: Colors.white),
        '네이버 로그인',
      ),
    };

    return SizedBox(
      height: 52,
      child: ElevatedButton(
        key: Key('btn-login-${provider.id}'),
        onPressed: enabled ? onPressed : null,
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: bg.withValues(alpha: 0.6),
          disabledForegroundColor: fg.withValues(alpha: 0.6),
          side: side,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Row(
          children: [
            SizedBox(width: 24, child: Center(child: mark)),
            Expanded(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            SizedBox(
              width: 24,
              child: loading
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: provider == SocialProvider.google
                            ? c.primary
                            : fg,
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _LetterMark extends StatelessWidget {
  const _LetterMark({required this.letter, required this.color});

  final String letter;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      letter,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w900,
        color: color,
        height: 1,
      ),
    );
  }
}
