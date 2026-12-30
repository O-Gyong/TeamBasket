import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/team/team_intent.dart';

/// 팀 관리 화면 일회성 사이드 이펙트 (`sealed class`).
sealed class TeamEffect {
  const TeamEffect();
}

final class TeamShowMessageEffect extends TeamEffect {
  const TeamShowMessageEffect(this.message, {this.isError = false});

  final String message;
  final bool isError;
}

/// [action] 확인 다이얼로그를 띄웁니다.
final class TeamConfirmEffect extends TeamEffect {
  const TeamConfirmEffect(this.action, {required this.teamName, this.member});

  final TeamConfirmAction action;
  final String teamName;
  final TeamMember? member;
}

/// 팀 이름 수정 다이얼로그를 띄웁니다.
final class TeamShowRenameDialogEffect extends TeamEffect {
  const TeamShowRenameDialogEffect(this.currentName);

  final String currentName;
}

/// [name]과 같은 이름의 팀이 있다고 알리고, 그래도 바꿀지 묻습니다.
final class TeamConfirmDuplicateRenameEffect extends TeamEffect {
  const TeamConfirmDuplicateRenameEffect(this.name);

  final String name;
}

/// [text]를 클립보드에 복사합니다.
final class TeamCopyToClipboardEffect extends TeamEffect {
  const TeamCopyToClipboardEffect(this.text);

  final String text;
}

/// 팀 관리 화면을 닫습니다 (나가기·팀 삭제·내보내짐·팀 전환).
final class TeamCloseEffect extends TeamEffect {
  const TeamCloseEffect();
}
