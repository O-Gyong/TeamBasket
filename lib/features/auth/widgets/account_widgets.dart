import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/icf_card.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/auth/auth_bloc.dart';
import 'package:team_basket/features/auth/auth_intent.dart';
import 'package:team_basket/features/auth/auth_state.dart';
import 'package:material_ui/material_ui.dart';

/// 로그아웃 확인 다이얼로그를 띄우고, 확인 시 [AuthSignOutRequested]를 전달합니다.
Future<void> confirmSignOut(BuildContext context) async {
  final bloc = context.read<AuthBloc>();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('로그아웃'),
      content: const Text('로그아웃할까요?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('취소'),
        ),
        TextButton(
          key: const Key('btn-sign-out-confirm'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('로그아웃'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    bloc.dispatch(const AuthSignOutRequested());
  }
}

String _providerCaption(AuthUser user) {
  final provider = user.provider;
  return provider == null ? '로그인됨' : '${provider.label} 계정으로 로그인됨';
}

/// 사용자 프로필 사진 (없거나 로드 실패 시 이름 첫 글자).
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.user, this.radius = 20});

  final AuthUser user;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final name = user.nameOrDefault;
    final photoUrl = user.photoUrl;

    return CircleAvatar(
      radius: radius,
      backgroundColor: c.primaryLight,
      foregroundImage: photoUrl == null || photoUrl.isEmpty
          ? null
          : NetworkImage(photoUrl),
      onForegroundImageError: photoUrl == null || photoUrl.isEmpty
          ? null
          : (_, _) {},
      child: Text(
        name.characters.first,
        style: TextStyle(
          color: c.primary,
          fontWeight: FontWeight.w800,
          fontSize: radius * 0.8,
        ),
      ),
    );
  }
}

/// 데스크톱 사이드바 하단 계정 영역 (프로필 + 로그아웃).
class AccountSidebarFooter extends StatelessWidget {
  const AccountSidebarFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, state) {
        final user = state.user;
        if (user == null) return const SizedBox.shrink();

        return Row(
          key: const Key('sidebar-account'),
          children: [
            AccountAvatar(user: user),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.nameOrDefault,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    _providerCaption(user),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              key: const Key('btn-sign-out'),
              tooltip: '로그아웃',
              onPressed: state.isBusy ? null : () => confirmSignOut(context),
              icon: Icon(
                Icons.logout_rounded,
                size: 20,
                color: c.textSecondary,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 모바일 '더보기' 허브의 계정 카드 (프로필 + 로그아웃).
class AccountMenuCard extends StatelessWidget {
  const AccountMenuCard({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, state) {
        final user = state.user;
        if (user == null) return const SizedBox.shrink();

        return IcfCard(
          key: const Key('more-account-card'),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              AccountAvatar(user: user, radius: 21),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.nameOrDefault,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _providerCaption(user),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              TextButton(
                key: const Key('more-sign-out'),
                onPressed: state.isBusy ? null : () => confirmSignOut(context),
                style: TextButton.styleFrom(foregroundColor: c.danger),
                child: const Text('로그아웃'),
              ),
            ],
          ),
        );
      },
    );
  }
}
