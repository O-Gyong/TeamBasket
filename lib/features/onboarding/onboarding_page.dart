import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/app_logo.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/onboarding/onboarding_bloc.dart';
import 'package:team_basket/features/onboarding/onboarding_intent.dart';
import 'package:team_basket/features/onboarding/onboarding_state.dart';
import 'package:material_ui/material_ui.dart';

/// 온보딩 화면 (약관 동의 → 팀 만들기/참여 → 수락 대기).
class OnboardingPage extends StatelessWidget {
  const OnboardingPage({super.key, required this.onSignOut});

  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Scaffold(
      key: const Key('onboarding-page'),
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            _Header(onSignOut: onSignOut),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: BlocBuilder<OnboardingBloc, OnboardingState>(
                      builder: (context, state) => switch (state.step) {
                        OnboardingStep.loading ||
                        OnboardingStep.ready => const _LoadingView(),
                        OnboardingStep.failure => _FailureView(state: state),
                        OnboardingStep.terms => _TermsView(state: state),
                        OnboardingStep.choose => const _ChooseView(),
                        OnboardingStep.createTeam => _CreateTeamView(
                          state: state,
                        ),
                        OnboardingStep.joinTeam => _JoinTeamView(state: state),
                        OnboardingStep.waiting => _WaitingView(state: state),
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onSignOut});

  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
      child: Row(
        children: [
          const AppLogo(size: 28, borderRadius: 8),
          const SizedBox(width: 8),
          Text(
            '팀바스켓',
            style: TextStyle(
              color: c.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const Spacer(),
          TextButton(
            key: const Key('btn-onboarding-sign-out'),
            onPressed: onSignOut,
            child: Text('로그아웃', style: TextStyle(color: c.textSecondary)),
          ),
        ],
      ),
    );
  }
}

/// 단계별 공통 머리말 (제목 + 설명).
class _Heading extends StatelessWidget {
  const _Heading({required this.title, this.subtitle, this.icon});

  final String title;
  final String? subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (icon != null) ...[
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: c.primaryLight,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(icon, color: c.primary, size: 32),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Text(
          title,
          textAlign: TextAlign.center,
          style: textTheme.headlineSmall?.copyWith(
            color: c.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(color: c.textSecondary),
          ),
        ],
        const SizedBox(height: 28),
      ],
    );
  }
}

/// 주 버튼 (진행 중이면 로딩 표시).
class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    this.loading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}

class _FormError extends StatelessWidget {
  const _FormError(this.message);

  final String? message;

  @override
  Widget build(BuildContext context) {
    final text = message;
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        text,
        key: const Key('onboarding-form-error'),
        style: TextStyle(color: context.icfColors.danger, fontSize: 13),
      ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Padding(
      key: const Key('onboarding-loading'),
      padding: const EdgeInsets.symmetric(vertical: 80),
      child: Center(child: CircularProgressIndicator(color: c.primary)),
    );
  }
}

class _FailureView extends StatelessWidget {
  const _FailureView({required this.state});

  final OnboardingState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('onboarding-failure'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(
          icon: Icons.cloud_off_rounded,
          title: '정보를 불러오지 못했습니다',
          subtitle: state.failureMessage ?? '잠시 후 다시 시도하세요.',
        ),
        _PrimaryButton(
          key: const Key('btn-onboarding-retry'),
          label: '다시 시도',
          onPressed: () => context.read<OnboardingBloc>().dispatch(
            const OnboardingRetried(),
          ),
        ),
      ],
    );
  }
}

class _TermsView extends StatelessWidget {
  const _TermsView({required this.state});

  final OnboardingState state;

  // 정식 약관 본문·개인정보처리방침 링크는 #23에서 확정합니다.
  static const _summary = [
    '팀바스켓은 팀원끼리 일정·전술·로스터를 함께 관리하는 서비스입니다.',
    '팀에 올린 글과 사진은 같은 팀 멤버에게 공개됩니다.',
    '욕설·혐오·음란물, 타인의 개인정보 등 부적절한 콘텐츠는 올릴 수 없으며, 발견되면 삭제되거나 이용이 제한될 수 있습니다.',
    '로그인 정보(이름, 프로필 사진)는 팀 운영과 멤버 표시에만 사용합니다.',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final bloc = context.read<OnboardingBloc>();
    return Column(
      key: const Key('onboarding-terms'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading(
          icon: Icons.verified_user_outlined,
          title: '이용약관 동의',
          subtitle: '팀바스켓을 시작하기 전에 아래 내용을 확인해 주세요.',
        ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: c.surfaceSolid,
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in _summary)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                          color: c.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          line,
                          style: TextStyle(
                            color: c.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Text(
                '약관 버전 ${TermsPolicy.currentVersion}',
                style: TextStyle(color: c.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          key: const Key('terms-checkbox'),
          value: state.termsChecked,
          onChanged: (v) => bloc.dispatch(OnboardingTermsToggled(v ?? false)),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(
            '[필수] 이용약관에 동의합니다',
            style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 12),
        _PrimaryButton(
          key: const Key('btn-terms-accept'),
          label: '동의하고 계속',
          loading: state.isSubmitting,
          onPressed: state.termsChecked
              ? () => bloc.dispatch(const OnboardingTermsAccepted())
              : null,
        ),
      ],
    );
  }
}

class _ChooseView extends StatelessWidget {
  const _ChooseView();

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<OnboardingBloc>();
    return Column(
      key: const Key('onboarding-choose'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(
          title: '${bloc.user.nameOrDefault}님, 환영합니다',
          subtitle: '새 팀을 만들거나, 팀장에게 받은 초대 코드로 참여하세요.',
        ),
        _ChoiceCard(
          key: const Key('btn-choose-create'),
          icon: Icons.add_circle_outline_rounded,
          title: '팀 만들기',
          description: '내가 팀장이 되어 팀원을 초대합니다.',
          onTap: () => bloc.dispatch(const OnboardingCreateSelected()),
        ),
        const SizedBox(height: 12),
        _ChoiceCard(
          key: const Key('btn-choose-join'),
          icon: Icons.vpn_key_outlined,
          title: '초대 코드로 참여',
          description: '팀장이 수락하면 팀에 들어갈 수 있습니다.',
          onTap: () => bloc.dispatch(const OnboardingJoinSelected()),
        ),
      ],
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Material(
      color: c.surfaceSolid,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: c.primaryLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: c.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: TextStyle(color: c.textSecondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const Key('btn-onboarding-back'),
        onPressed: enabled
            ? () => context.read<OnboardingBloc>().dispatch(
                const OnboardingBackToChoice(),
              )
            : null,
        icon: const Icon(Icons.arrow_back_rounded, size: 18),
        label: const Text('뒤로'),
      ),
    );
  }
}

class _CreateTeamView extends StatefulWidget {
  const _CreateTeamView({required this.state});

  final OnboardingState state;

  @override
  State<_CreateTeamView> createState() => _CreateTeamViewState();
}

class _CreateTeamViewState extends State<_CreateTeamView> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    context.read<OnboardingBloc>().dispatch(
      OnboardingTeamNameSubmitted(_controller.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final bloc = context.read<OnboardingBloc>();
    return Column(
      key: const Key('onboarding-create'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BackButton(enabled: !state.isSubmitting),
        const _Heading(
          icon: Icons.groups_rounded,
          title: '팀 만들기',
          subtitle: '팀 이름은 나중에 바꿀 수 있습니다.',
        ),
        TextField(
          key: const Key('input-team-name'),
          controller: _controller,
          enabled: !state.isSubmitting,
          autofocus: true,
          maxLength: TeamNames.maxLength,
          textInputAction: TextInputAction.done,
          onChanged: (_) => bloc.dispatch(const OnboardingTeamNameEdited()),
          onSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: '팀 이름',
            hintText: '예) 한강 농구회',
          ),
        ),
        _FormError(state.formError),
        const SizedBox(height: 16),
        if (state.duplicateTeamName == null)
          _PrimaryButton(
            key: const Key('btn-create-team'),
            label: '팀 만들기',
            loading: state.isSubmitting,
            onPressed: _submit,
          )
        else ...[
          const _DuplicateNameNotice(),
          const SizedBox(height: 16),
          _PrimaryButton(
            key: const Key('btn-duplicate-join'),
            label: '초대 코드 입력',
            onPressed: state.isSubmitting
                ? null
                : () => bloc.dispatch(const OnboardingJoinSelected()),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const Key('btn-duplicate-create'),
            onPressed: state.isSubmitting
                ? null
                : () => bloc.dispatch(const OnboardingDuplicateNameConfirmed()),
            child: state.isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : const Text('그래도 만들기'),
          ),
        ],
      ],
    );
  }
}

/// 같은 이름의 팀이 이미 있다는 안내 (이름 중복은 허용).
class _DuplicateNameNotice extends StatelessWidget {
  const _DuplicateNameNotice();

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Container(
      key: const Key('duplicate-name-notice'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.primaryLight,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: c.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '같은 이름의 팀이 이미 있어요',
                  style: TextStyle(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '대소문자와 띄어쓰기는 구분하지 않아요. 이미 있는 팀에 들어가려면 팀장에게 초대 코드를 받아 주세요.',
                  style: TextStyle(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _JoinTeamView extends StatefulWidget {
  const _JoinTeamView({required this.state});

  final OnboardingState state;

  @override
  State<_JoinTeamView> createState() => _JoinTeamViewState();
}

class _JoinTeamViewState extends State<_JoinTeamView> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _lookup() {
    context.read<OnboardingBloc>().dispatch(
      OnboardingInviteCodeSubmitted(_controller.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final state = widget.state;
    final preview = state.invitePreview;
    return Column(
      key: const Key('onboarding-join'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BackButton(enabled: !state.isSubmitting),
        const _Heading(
          icon: Icons.vpn_key_outlined,
          title: '초대 코드로 참여',
          subtitle: '팀장에게 받은 8자리 초대 코드를 입력하세요.',
        ),
        TextField(
          key: const Key('input-invite-code'),
          controller: _controller,
          enabled: !state.isSubmitting,
          autofocus: true,
          // 공백·하이픈이 섞인 코드를 붙여 넣어도 잘리지 않도록 여유를 둡니다.
          maxLength: 20,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [_UpperCaseFormatter()],
          textInputAction: TextInputAction.search,
          onChanged: (_) => context.read<OnboardingBloc>().dispatch(
            const OnboardingInviteCodeEdited(),
          ),
          onSubmitted: (_) => _lookup(),
          style: const TextStyle(letterSpacing: 2, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(
            labelText: '초대 코드',
            hintText: 'ABCD2345',
            counterText: '',
          ),
        ),
        _FormError(state.formError),
        const SizedBox(height: 16),
        if (preview == null)
          _PrimaryButton(
            key: const Key('btn-lookup-code'),
            label: '코드 확인',
            loading: state.isSubmitting,
            onPressed: _lookup,
          )
        else ...[
          Container(
            key: const Key('invite-preview'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.primaryLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.groups_rounded, color: c.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    preview.teamName.isEmpty ? '이름 없는 팀' : preview.teamName,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _PrimaryButton(
            key: const Key('btn-join-confirm'),
            label: '이 팀에 가입 요청',
            loading: state.isSubmitting,
            onPressed: () => context.read<OnboardingBloc>().dispatch(
              const OnboardingJoinConfirmed(),
            ),
          ),
        ],
      ],
    );
  }
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

class _WaitingView extends StatelessWidget {
  const _WaitingView({required this.state});

  final OnboardingState state;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final request = state.activeRequest;
    final bloc = context.read<OnboardingBloc>();
    if (request == null) return const _LoadingView();
    final teamName = request.teamName.isEmpty ? '팀' : "'${request.teamName}' 팀";

    if (request.isRejected) {
      return Column(
        key: const Key('onboarding-rejected'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Heading(
            icon: Icons.block_rounded,
            title: '가입 요청이 거절되었습니다',
            subtitle:
                '$teamName이 가입 요청을 거절했습니다. 다른 초대 코드로 참여하거나 팀을 직접 만들 수 있습니다.',
          ),
          _PrimaryButton(
            key: const Key('btn-ack-rejected'),
            label: '확인',
            loading: state.isSubmitting,
            onPressed: () =>
                bloc.dispatch(const OnboardingJoinRequestDismissed()),
          ),
        ],
      );
    }

    return Column(
      key: const Key('onboarding-waiting'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(
          icon: Icons.hourglass_top_rounded,
          title: '수락을 기다리고 있습니다',
          subtitle: '$teamName에 가입을 요청했습니다.\n팀장이 수락하면 바로 시작할 수 있습니다.',
        ),
        SizedBox(
          height: 52,
          child: OutlinedButton(
            key: const Key('btn-cancel-request'),
            onPressed: state.isSubmitting
                ? null
                : () => bloc.dispatch(const OnboardingJoinRequestDismissed()),
            style: OutlinedButton.styleFrom(
              foregroundColor: c.danger,
              side: BorderSide(color: c.danger),
            ),
            child: const Text(
              '가입 요청 취소',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
