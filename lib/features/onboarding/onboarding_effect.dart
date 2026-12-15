/// 온보딩 일회성 사이드 이펙트.
sealed class OnboardingEffect {
  const OnboardingEffect();
}

/// 스낵바 메시지 표시.
final class OnboardingShowMessageEffect extends OnboardingEffect {
  const OnboardingShowMessageEffect(this.message);

  final String message;
}
