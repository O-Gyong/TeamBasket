import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/entities/default_data.dart';
import 'package:team_basket/domain/entities/lineup_quarter.dart';
import 'package:team_basket/domain/entities/roster_player.dart';
import 'package:team_basket/domain/entities/rule_item.dart';
import 'package:team_basket/domain/entities/schedule_game.dart';
import 'package:team_basket/domain/entities/skill_item.dart';
import 'package:team_basket/domain/entities/tactic_item.dart';
import 'package:team_basket/domain/entities/team_data_key.dart';

/// 현재 팀의 데이터 6종과 동기화 상태를 담는 단일 불변 도메인 스냅샷.
///
/// - 팀이 열려 있지 않은 로컬 모드(`teamId == null`, Firebase 미연결·테스트)에서는
///   기본 스킬·규칙·라인업을 보여 줍니다.
/// - 팀을 열면 [TeamSnapshot.forTeam]으로 빈 상태에서 시작해 그 팀의 캐시·원격 데이터만 채웁니다.
class TeamSnapshot extends Equatable {
  const TeamSnapshot({
    this.teamId,
    this.roster = const [],
    this.schedule = const [],
    this.skills = DefaultTeamData.skills,
    this.rules = DefaultTeamData.rules,
    this.tactics = const [],
    this.lineups = DefaultTeamData.lineups,
    this.isInitialized = false,
    this.isRemoteConnected = false,
    this.lastError,
  });

  /// [teamId] 팀을 열 때의 빈 초기 상태 (기본 데이터 없음).
  const TeamSnapshot.forTeam(String this.teamId)
    : roster = const [],
      schedule = const [],
      skills = const [],
      rules = const [],
      tactics = const [],
      lineups = const [],
      isInitialized = false,
      isRemoteConnected = false,
      lastError = null;

  /// 현재 열린 팀 ID. `null`이면 로컬 모드입니다.
  final String? teamId;
  final List<RosterPlayer> roster;
  final List<ScheduleGame> schedule;
  final List<SkillItem> skills;
  final List<RuleItem> rules;
  final List<TacticItem> tactics;
  final List<LineupQuarter> lineups;
  final bool isInitialized;
  final bool isRemoteConnected;
  final String? lastError;

  /// [key] 종류의 항목 목록.
  List<TeamDataItem> itemsOf(TeamDataKey key) => switch (key) {
    TeamDataKey.roster => roster,
    TeamDataKey.schedule => schedule,
    TeamDataKey.skills => skills,
    TeamDataKey.rules => rules,
    TeamDataKey.tactics => tactics,
    TeamDataKey.lineups => lineups,
  };

  /// [key] 종류의 항목 목록을 [items]로 교체한 스냅샷.
  ///
  /// [items]의 타입이 [key]와 맞지 않으면 즉시 [TypeError]가 발생합니다.
  TeamSnapshot withItems(TeamDataKey key, List<TeamDataItem> items) {
    return switch (key) {
      TeamDataKey.roster => copyWith(
        roster: List<RosterPlayer>.unmodifiable(items.cast<RosterPlayer>()),
      ),
      TeamDataKey.schedule => copyWith(
        schedule: List<ScheduleGame>.unmodifiable(items.cast<ScheduleGame>()),
      ),
      TeamDataKey.skills => copyWith(
        skills: List<SkillItem>.unmodifiable(items.cast<SkillItem>()),
      ),
      TeamDataKey.rules => copyWith(
        rules: List<RuleItem>.unmodifiable(items.cast<RuleItem>()),
      ),
      TeamDataKey.tactics => copyWith(
        tactics: List<TacticItem>.unmodifiable(items.cast<TacticItem>()),
      ),
      TeamDataKey.lineups => copyWith(
        lineups: List<LineupQuarter>.unmodifiable(items.cast<LineupQuarter>()),
      ),
    };
  }

  TeamSnapshot copyWith({
    List<RosterPlayer>? roster,
    List<ScheduleGame>? schedule,
    List<SkillItem>? skills,
    List<RuleItem>? rules,
    List<TacticItem>? tactics,
    List<LineupQuarter>? lineups,
    bool? isInitialized,
    bool? isRemoteConnected,
    String? lastError,
    bool clearError = false,
  }) {
    return TeamSnapshot(
      teamId: teamId,
      roster: roster ?? this.roster,
      schedule: schedule ?? this.schedule,
      skills: skills ?? this.skills,
      rules: rules ?? this.rules,
      tactics: tactics ?? this.tactics,
      lineups: lineups ?? this.lineups,
      isInitialized: isInitialized ?? this.isInitialized,
      isRemoteConnected: isRemoteConnected ?? this.isRemoteConnected,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }

  @override
  List<Object?> get props => [
    teamId,
    roster,
    schedule,
    skills,
    rules,
    tactics,
    lineups,
    isInitialized,
    isRemoteConnected,
    lastError,
  ];
}
