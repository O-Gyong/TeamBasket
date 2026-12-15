import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/icf_badge.dart';
import 'package:team_basket/core/widgets/icf_card.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/team/team_page.dart';
import 'package:material_ui/material_ui.dart';

/// 열린 팀의 이름·내 역할을 스냅샷에서 읽어 [builder]로 그립니다.
class _TeamSnapshotBuilder extends StatelessWidget {
  const _TeamSnapshotBuilder({required this.builder});

  final Widget Function(BuildContext context, TeamSnapshot snapshot) builder;

  @override
  Widget build(BuildContext context) {
    final repository = context.read<TeamDataRepository>();
    return StreamBuilder<TeamSnapshot>(
      stream: repository.watchSnapshot(),
      initialData: repository.currentSnapshot,
      builder: (context, snap) =>
          builder(context, snap.data ?? repository.currentSnapshot),
    );
  }
}

/// 모바일 '더보기' 허브의 팀 카드 (팀 이름 + 팀 관리 진입).
class TeamMenuCard extends StatelessWidget {
  const TeamMenuCard({
    super.key,
    required this.myUid,
    required this.teamRepository,
  });

  final String myUid;
  final TeamRepository teamRepository;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return _TeamSnapshotBuilder(
      builder: (context, snapshot) {
        if (snapshot.teamId == null) return const SizedBox.shrink();
        final role = snapshot.myRole;
        return IcfCard(
          key: const Key('more-team-card'),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          onTap: () => openTeamManagement(
            context,
            myUid: myUid,
            teamRepository: teamRepository,
          ),
          child: Row(
            children: [
              Icon(Icons.groups_rounded, color: c.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      snapshot.team?.name ?? '내 팀',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '팀 관리 · 멤버 · 초대 코드',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (role != null) ...[
                IcfBadge(label: role.label, variant: IcfBadgeVariant.neutral),
                const SizedBox(width: 6),
              ],
              Icon(Icons.chevron_right_rounded, color: c.textSecondary),
            ],
          ),
        );
      },
    );
  }
}

/// 데스크톱 사이드바 하단의 팀 관리 진입 버튼.
class TeamSidebarEntry extends StatelessWidget {
  const TeamSidebarEntry({
    super.key,
    required this.myUid,
    required this.teamRepository,
  });

  final String myUid;
  final TeamRepository teamRepository;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return _TeamSnapshotBuilder(
      builder: (context, snapshot) {
        if (snapshot.teamId == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: OutlinedButton.icon(
            key: const Key('sidebar-team'),
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              foregroundColor: c.textPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            onPressed: () => openTeamManagement(
              context,
              myUid: myUid,
              teamRepository: teamRepository,
            ),
            icon: Icon(Icons.groups_rounded, size: 20, color: c.primary),
            label: Text(
              snapshot.team?.name ?? '팀 관리',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      },
    );
  }
}
