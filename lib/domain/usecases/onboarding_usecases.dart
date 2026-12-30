import 'dart:math';

import 'package:team_basket/domain/entities/entities.dart';

/// 초대 코드 규칙 (`docs/team-data-design.md` 4.5).
///
/// 8자, 혼동되는 `0 O 1 I`를 뺀 32종 문자. 조합 수 32^8 ≈ 1.1조.
abstract final class InviteCodes {
  static const String alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const int length = 8;

  static String generate([Random? random]) {
    final rng = random ?? Random.secure();
    return String.fromCharCodes(
      List.generate(
        length,
        (_) => alphabet.codeUnitAt(rng.nextInt(alphabet.length)),
      ),
    );
  }

  /// 입력을 대문자로 바꾸고 공백·하이픈을 뺀 뒤 형식이 맞으면 반환합니다. 틀리면 `null`.
  static String? normalize(String input) {
    final code = input.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
    if (code.length != length) return null;
    for (final unit in code.codeUnits) {
      if (!alphabet.codeUnits.contains(unit)) return null;
    }
    return code;
  }
}

/// 팀 이름 규칙 (1~30자, 앞뒤 공백 제거).
abstract final class TeamNames {
  static const int maxLength = 30;

  /// 문제가 있으면 안내 문구, 없으면 `null`.
  static String? validate(String input) {
    final name = input.trim();
    if (name.isEmpty) return '팀 이름을 입력하세요.';
    if (name.runes.length > maxLength) {
      return '팀 이름은 $maxLength자 이내로 입력하세요.';
    }
    return null;
  }

  /// 같은 이름인지 비교할 때 쓰는 값 (`teams.nameKey`): 공백을 모두 빼고 소문자로 바꿉니다.
  ///
  /// `functions/src/team.ts`의 `teamNameKey`와 규칙이 같아야 합니다.
  static String keyOf(String input) =>
      input.replaceAll(_whitespace, '').toLowerCase();

  static final RegExp _whitespace = RegExp(r'\s+');
}

/// 소속 팀 중 열 팀을 고릅니다: 마지막 사용 팀이 있으면 그 팀, 없으면 가장 먼저 가입한 팀.
String? pickTeamToOpen(
  List<TeamMember> memberships, {
  String? preferredTeamId,
}) {
  if (memberships.isEmpty) return null;
  if (preferredTeamId != null &&
      memberships.any((m) => m.teamId == preferredTeamId)) {
    return preferredTeamId;
  }
  final sorted = [...memberships]
    ..sort((a, b) {
      final at = a.joinedAt, bt = b.joinedAt;
      if (at == null || bt == null) return 0;
      return at.compareTo(bt);
    });
  return sorted.first.teamId;
}

/// 대기 화면에 보여 줄 가입 요청: 가장 최근 요청 (대기 중인 요청 우선).
JoinRequest? activeJoinRequest(List<JoinRequest> requests) {
  if (requests.isEmpty) return null;
  int byNewest(JoinRequest a, JoinRequest b) {
    final at = a.requestedAt, bt = b.requestedAt;
    if (at == null && bt == null) return 0;
    if (at == null) return -1; // 방금 보내 서버 시각이 아직 없는 요청이 가장 최근
    if (bt == null) return 1;
    return bt.compareTo(at);
  }

  final pending = requests.where((r) => r.isPending).toList()..sort(byNewest);
  if (pending.isNotEmpty) return pending.first;
  return ([...requests]..sort(byNewest)).first;
}
