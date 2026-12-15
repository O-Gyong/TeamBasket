import 'package:team_basket/domain/domain.dart';

/// 스킬 탭 사용자 액션 및 시스템 입력 Intent (`sealed class`).
sealed class SkillsIntent {
  const SkillsIntent();
}

final class SkillsStarted extends SkillsIntent {
  const SkillsStarted();
}

final class SkillsSnapshotUpdated extends SkillsIntent {
  const SkillsSnapshotUpdated(this.snapshot);

  final TeamSnapshot snapshot;
}

final class SkillsOpenCreateModalRequested extends SkillsIntent {
  const SkillsOpenCreateModalRequested();
}

final class SkillsOpenEditModalRequested extends SkillsIntent {
  const SkillsOpenEditModalRequested(this.skill);

  final SkillItem skill;
}

final class SkillsSaved extends SkillsIntent {
  const SkillsSaved(this.skill);

  final SkillItem skill;
}

final class SkillsDeleteRequested extends SkillsIntent {
  const SkillsDeleteRequested(this.skill);

  final SkillItem skill;
}

final class SkillsDeleteConfirmed extends SkillsIntent {
  const SkillsDeleteConfirmed(this.skillId);

  final String skillId;
}

final class SkillsOpenLinkRequested extends SkillsIntent {
  const SkillsOpenLinkRequested(this.rawUrl);

  final String rawUrl;
}
