import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/icf_badge.dart';
import 'package:team_basket/core/widgets/icf_card.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/team/team_bloc.dart';
import 'package:team_basket/features/team/team_effect.dart';
import 'package:team_basket/features/team/team_intent.dart';
import 'package:team_basket/features/team/team_state.dart';
import 'package:material_ui/material_ui.dart';

/// 팀 관리 화면을 엽니다 (모바일 '더보기', 데스크톱 사이드바에서 진입).
Future<void> openTeamManagement(
  BuildContext context, {
  required String myUid,
  required TeamRepository teamRepository,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => TeamPage(myUid: myUid, teamRepository: teamRepository),
    ),
  );
}

/// 팀 관리 페이지 (#19): 팀 정보, 초대 코드, 가입 요청, 멤버, 나가기·삭제.
class TeamPage extends StatelessWidget {
  const TeamPage({
    super.key,
    required this.myUid,
    required this.teamRepository,
  });

  final String myUid;
  final TeamRepository teamRepository;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<TeamBloc>(
      create: (context) => TeamBloc(
        myUid: myUid,
        teamRepository: teamRepository,
        teamDataRepository: context.read<TeamDataRepository>(),
      )..dispatch(const TeamStarted()),
      child: MviEffectListener<TeamBloc, TeamEffect>(
        onEffect: _handleEffect,
        child: Scaffold(
          key: const Key('team-page'),
          appBar: AppBar(title: const Text('팀 관리')),
          body: const _TeamView(),
        ),
      ),
    );
  }

  static void _handleEffect(BuildContext context, TeamEffect effect) {
    final bloc = context.read<TeamBloc>();
    switch (effect) {
      case TeamShowMessageEffect(:final message, :final isError):
        _showSnack(context, message, isError: isError);
      case TeamCopyToClipboardEffect(:final text):
        Clipboard.setData(ClipboardData(text: text));
        _showSnack(context, '초대 코드 $text 를 복사했습니다.');
      case TeamShowRenameDialogEffect(:final currentName):
        showDialog<String>(
          context: context,
          builder: (_) => _RenameDialog(initialName: currentName),
        ).then((name) {
          if (name != null && !bloc.isClosed) {
            bloc.dispatch(TeamRenameSubmitted(name));
          }
        });
      case TeamConfirmDuplicateRenameEffect(:final name):
        showDialog<bool>(
          context: context,
          builder: (_) => _ConfirmDialog(
            title: '같은 이름의 팀이 있습니다',
            body:
                "'$name'과(와) 같은 이름의 팀이 이미 있습니다. "
                '대소문자와 띄어쓰기는 구분하지 않습니다. 그래도 바꿀까요?',
            confirmLabel: '그래도 바꾸기',
            isDanger: false,
          ),
        ).then((ok) {
          if (ok == true && !bloc.isClosed) {
            bloc.dispatch(TeamDuplicateRenameConfirmed(name));
          }
        });
      case TeamConfirmEffect():
        _confirm(context, effect).then((ok) {
          if (ok == true && !bloc.isClosed) {
            bloc.dispatch(
              TeamActionConfirmed(effect.action, member: effect.member),
            );
          }
        });
      case TeamCloseEffect():
        _closePage(context);
    }
  }

  /// 위에 떠 있는 다이얼로그까지 닫고 팀 관리 페이지를 확실히 내립니다.
  static void _closePage(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final navigator = Navigator.of(context);
    navigator.popUntil((r) => r == route);
    if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  static void _showSnack(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    final c = context.icfColors;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? c.danger : null,
        ),
      );
  }

  static Future<bool?> _confirm(BuildContext context, TeamConfirmEffect e) {
    final name = memberNameOf(e.member?.displayName);
    final (title, body, label, danger) = switch (e.action) {
      TeamConfirmAction.regenerateInviteCode => (
        '초대 코드 새로 만들기',
        '새 코드를 만들면 지금 코드로는 더 이상 가입 요청을 보낼 수 없습니다.',
        '새로 만들기',
        false,
      ),
      TeamConfirmAction.removeMember => (
        '멤버 내보내기',
        "'$name'님을 팀에서 내보낼까요? 작성한 항목은 팀에 남습니다.",
        '내보내기',
        true,
      ),
      TeamConfirmAction.transferOwnership => (
        '팀장 넘기기',
        "'$name'님에게 팀장을 넘길까요? 나는 팀원이 되며, 되돌리려면 새 팀장이 다시 넘겨야 합니다.",
        '넘기기',
        false,
      ),
      TeamConfirmAction.leaveTeam => (
        '팀 나가기',
        "'${e.teamName}' 팀에서 나갈까요? 다시 들어오려면 초대 코드로 가입 요청을 보내야 합니다.",
        '나가기',
        true,
      ),
      TeamConfirmAction.deleteTeam => (
        '팀 삭제',
        "'${e.teamName}' 팀의 일정·전술·로스터·사진이 모두 영구 삭제되고 모든 멤버가 팀에서 빠집니다. "
            '되돌릴 수 없습니다.',
        '삭제',
        true,
      ),
    };
    return showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmDialog(
        title: title,
        body: body,
        confirmLabel: label,
        isDanger: danger,
        // 팀 삭제는 팀 이름을 직접 입력해야 버튼이 켜집니다.
        requiredText: e.action == TeamConfirmAction.deleteTeam
            ? e.teamName
            : null,
      ),
    );
  }
}

class _TeamView extends StatelessWidget {
  const _TeamView();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TeamBloc, TeamState>(
      builder: (context, state) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TeamInfoCard(state: state),
                  if (state.canManageInviteCode) ...[
                    const SizedBox(height: 14),
                    _InviteCodeCard(state: state),
                  ],
                  if (state.canManageRequests) ...[
                    const SizedBox(height: 14),
                    _RequestsCard(state: state),
                  ],
                  const SizedBox(height: 14),
                  _MembersCard(state: state),
                  if (state.canLeave || state.canDeleteTeam) ...[
                    const SizedBox(height: 14),
                    _DangerCard(state: state),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.titleMedium),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

IcfBadgeVariant _roleVariant(TeamRole role) => switch (role) {
  TeamRole.owner => IcfBadgeVariant.accent,
  TeamRole.manager => IcfBadgeVariant.cyan,
  TeamRole.member => IcfBadgeVariant.neutral,
};

class _TeamInfoCard extends StatelessWidget {
  const _TeamInfoCard({required this.state});

  final TeamState state;

  @override
  Widget build(BuildContext context) {
    final team = state.team;
    final role = state.myRole;
    final bloc = context.read<TeamBloc>();

    return IcfCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  team?.name ?? '팀 정보를 불러오는 중…',
                  key: const Key('team-name'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (role != null)
                      IcfBadge(
                        label: '내 역할 · ${role.label}',
                        variant: _roleVariant(role),
                      ),
                    if (team != null)
                      Text(
                        '멤버 ${team.memberCount}명',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (state.canEditTeam)
            IconButton(
              key: const Key('btn-team-rename'),
              tooltip: '팀 이름 바꾸기',
              onPressed: state.isBusy
                  ? null
                  : () => bloc.dispatch(const TeamRenameRequested()),
              icon: const Icon(Icons.edit_rounded),
            ),
        ],
      ),
    );
  }
}

class _InviteCodeCard extends StatelessWidget {
  const _InviteCodeCard({required this.state});

  final TeamState state;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final code = state.team?.inviteCode ?? '';
    final bloc = context.read<TeamBloc>();

    return IcfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle('초대 코드'),
          Text(
            '함께할 사람에게 이 코드를 알려 주세요. 가입 요청은 아래에서 수락합니다.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  code.isEmpty ? '—' : code,
                  key: const Key('team-invite-code'),
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 4,
                    color: c.primary,
                  ),
                ),
              ),
              IconButton(
                key: const Key('btn-copy-invite-code'),
                tooltip: '복사',
                onPressed: code.isEmpty
                    ? null
                    : () => bloc.dispatch(const TeamCopyInviteCodeRequested()),
                icon: const Icon(Icons.copy_rounded),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('btn-regenerate-invite-code'),
              onPressed: state.isBusy
                  ? null
                  : () => bloc.dispatch(
                      const TeamRegenerateInviteCodeRequested(),
                    ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('새 코드 만들기'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestsCard extends StatelessWidget {
  const _RequestsCard({required this.state});

  final TeamState state;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final bloc = context.read<TeamBloc>();
    final requests = state.requests;

    return IcfCard(
      key: const Key('team-requests'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(
            '가입 요청',
            trailing: requests.isEmpty
                ? null
                : IcfBadge(label: '${requests.length}건'),
          ),
          if (requests.isEmpty)
            Text(
              '대기 중인 가입 요청이 없습니다.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          for (final request in requests)
            Padding(
              key: Key('request-${request.uid}'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  _Avatar(
                    name: request.displayName,
                    photoUrl: request.photoUrl,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      memberNameOf(request.displayName),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    key: Key('btn-reject-${request.uid}'),
                    style: TextButton.styleFrom(foregroundColor: c.danger),
                    onPressed: state.isBusy
                        ? null
                        : () => bloc.dispatch(TeamRejectRequested(request)),
                    child: const Text('거절'),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    key: Key('btn-accept-${request.uid}'),
                    onPressed: state.isBusy
                        ? null
                        : () => bloc.dispatch(TeamAcceptRequested(request)),
                    child: const Text('수락'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

enum _MemberMenu { remove, transfer }

class _MembersCard extends StatelessWidget {
  const _MembersCard({required this.state});

  final TeamState state;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final bloc = context.read<TeamBloc>();

    return IcfCard(
      key: const Key('team-members'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle('멤버 ${state.members.length}명'),
          if (state.isLoadingMembers)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (state.loadError != null)
            Text(state.loadError!, style: TextStyle(color: c.danger)),
          for (final member in state.members)
            Padding(
              key: Key('member-${member.uid}'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  _Avatar(name: member.displayName, photoUrl: member.photoUrl),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      member.uid == state.myUid
                          ? '${memberNameOf(member.displayName)} (나)'
                          : memberNameOf(member.displayName),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IcfBadge(
                    label: member.role.label,
                    variant: _roleVariant(member.role),
                  ),
                  _memberMenu(context, bloc, member),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _memberMenu(BuildContext context, TeamBloc bloc, TeamMember member) {
    final canRemove = state.canRemove(member);
    final canTransfer = state.canTransferTo(member);
    if (!canRemove && !canTransfer) return const SizedBox(width: 48);
    return PopupMenuButton<_MemberMenu>(
      key: Key('member-menu-${member.uid}'),
      enabled: !state.isBusy,
      tooltip: '멤버 관리',
      onSelected: (choice) => bloc.dispatch(switch (choice) {
        _MemberMenu.remove => TeamRemoveMemberRequested(member),
        _MemberMenu.transfer => TeamTransferOwnershipRequested(member),
      }),
      itemBuilder: (_) => [
        if (canTransfer)
          const PopupMenuItem(
            key: Key('menu-transfer'),
            value: _MemberMenu.transfer,
            child: Text('팀장 넘기기'),
          ),
        if (canRemove)
          const PopupMenuItem(
            key: Key('menu-remove'),
            value: _MemberMenu.remove,
            child: Text('팀에서 내보내기'),
          ),
      ],
    );
  }
}

class _DangerCard extends StatelessWidget {
  const _DangerCard({required this.state});

  final TeamState state;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final bloc = context.read<TeamBloc>();

    return IcfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle('팀 나가기 · 삭제'),
          if (state.canLeave)
            OutlinedButton(
              key: const Key('btn-leave-team'),
              style: OutlinedButton.styleFrom(foregroundColor: c.danger),
              onPressed: state.isBusy
                  ? null
                  : () => bloc.dispatch(const TeamLeaveRequested()),
              child: const Text('팀 나가기'),
            ),
          if (state.canDeleteTeam) ...[
            Text(
              '팀장은 팀을 나갈 수 없습니다. 다른 멤버에게 팀장을 넘긴 뒤 나가거나, 팀을 삭제하세요.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            FilledButton(
              key: const Key('btn-delete-team'),
              style: FilledButton.styleFrom(backgroundColor: c.danger),
              onPressed: state.isBusy
                  ? null
                  : () => bloc.dispatch(const TeamDeleteRequested()),
              child: const Text('팀 삭제'),
            ),
          ],
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({this.name, this.photoUrl});

  final String? name;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final url = photoUrl;
    final hasPhoto = url != null && url.isNotEmpty;
    return CircleAvatar(
      radius: 18,
      backgroundColor: c.primaryLight,
      foregroundImage: hasPhoto ? NetworkImage(url) : null,
      onForegroundImageError: hasPhoto ? (_, _) {} : null,
      child: Text(
        memberNameOf(name).characters.first,
        style: TextStyle(color: c.primary, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog({
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.isDanger,
    this.requiredText,
  });

  final String title;
  final String body;
  final String confirmLabel;
  final bool isDanger;

  /// 입력해야 확인 버튼이 켜지는 문구 (팀 삭제 시 팀 이름).
  final String? requiredText;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  String _typed = '';

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    final required = widget.requiredText;
    final enabled =
        required == null || (required.isNotEmpty && _typed.trim() == required);

    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.body),
          if (required != null) ...[
            const SizedBox(height: 14),
            Text("확인을 위해 팀 이름 '$required'을(를) 입력하세요."),
            const SizedBox(height: 8),
            TextField(
              key: const Key('input-confirm-text'),
              autofocus: true,
              onChanged: (value) => setState(() => _typed = value),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('취소'),
        ),
        TextButton(
          key: const Key('btn-confirm-action'),
          style: TextButton.styleFrom(
            foregroundColor: widget.isDanger ? c.danger : null,
          ),
          onPressed: enabled ? () => Navigator.of(context).pop(true) : null,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('팀 이름 바꾸기'),
      content: TextField(
        key: const Key('input-team-rename'),
        controller: _controller,
        autofocus: true,
        maxLength: TeamNames.maxLength,
        decoration: const InputDecoration(hintText: '팀 이름'),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        TextButton(
          key: const Key('btn-rename-save'),
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('저장'),
        ),
      ],
    );
  }
}
