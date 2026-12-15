import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/onboarding/onboarding_bloc.dart';
import 'package:team_basket/features/onboarding/onboarding_effect.dart';
import 'package:team_basket/features/onboarding/onboarding_intent.dart';
import 'package:team_basket/features/onboarding/onboarding_page.dart';
import 'package:team_basket/features/onboarding/onboarding_state.dart';
import 'package:material_ui/material_ui.dart';

/// 로그인한 사용자가 약관에 동의하고 팀에 소속되기 전까지 앱 본문 대신 온보딩 화면을 보여 줍니다.
///
/// 사용자가 바뀌면 새 상태로 시작하도록 `ValueKey(user.uid)`로 만들어 주세요.
class OnboardingGate extends StatelessWidget {
  const OnboardingGate({
    super.key,
    required this.user,
    required this.teamRepository,
    required this.teamDataRepository,
    required this.onSignOut,
    required this.child,
  });

  final AuthUser user;
  final TeamRepository teamRepository;
  final TeamDataRepository teamDataRepository;

  /// 온보딩 화면의 로그아웃 버튼 (확인 다이얼로그는 호출하는 쪽에서).
  final VoidCallback onSignOut;

  /// 팀이 열린 뒤 보여 줄 앱 본문.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<OnboardingBloc>(
      create: (_) => OnboardingBloc(
        user: user,
        teamRepository: teamRepository,
        teamDataRepository: teamDataRepository,
      )..dispatch(const OnboardingStarted()),
      child: MviEffectListener<OnboardingBloc, OnboardingEffect>(
        onEffect: (context, effect) {
          switch (effect) {
            case OnboardingShowMessageEffect(:final message):
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(message)));
          }
        },
        child: BlocBuilder<OnboardingBloc, OnboardingState>(
          buildWhen: (prev, next) =>
              (prev.step == OnboardingStep.ready) !=
              (next.step == OnboardingStep.ready),
          builder: (context, state) => state.step == OnboardingStep.ready
              ? child
              : OnboardingPage(onSignOut: onSignOut),
        ),
      ),
    );
  }
}
