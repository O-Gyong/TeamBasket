import 'package:team_basket/domain/domain.dart';

/// 스킬 탭 일회성 사이드 이펙트 (`sealed class`).
sealed class SkillsEffect {
  const SkillsEffect();
}

final class SkillsShowFormModalEffect extends SkillsEffect {
  const SkillsShowFormModalEffect({
    this.initialSkill,
    this.suggestedCategories = const [],
  });

  final SkillItem? initialSkill;
  final List<String> suggestedCategories;
}

final class SkillsConfirmDeleteEffect extends SkillsEffect {
  const SkillsConfirmDeleteEffect(this.skill);

  final SkillItem skill;
}

final class SkillsOpenExternalUrlEffect extends SkillsEffect {
  const SkillsOpenExternalUrlEffect(this.uri);

  final Uri uri;
}

final class SkillsShowMessageEffect extends SkillsEffect {
  const SkillsShowMessageEffect(this.message, {this.isError = false});

  final String message;
  final bool isError;
}
