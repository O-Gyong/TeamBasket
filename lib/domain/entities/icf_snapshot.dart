import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/entities/default_data.dart';
import 'package:team_basket/domain/entities/lineup_quarter.dart';
import 'package:team_basket/domain/entities/roster_player.dart';
import 'package:team_basket/domain/entities/rule_item.dart';
import 'package:team_basket/domain/entities/schedule_game.dart';
import 'package:team_basket/domain/entities/skill_item.dart';
import 'package:team_basket/domain/entities/tactic_item.dart';

/// ICF 6개 컬렉션과 동기화 상태를 담는 단일 불변 도메인 스냅샷.
class IcfSnapshot extends Equatable {
  const IcfSnapshot({
    this.roster = const [],
    this.schedule = const [],
    this.skills = DefaultIcfData.skills,
    this.rules = DefaultIcfData.rules,
    this.tactics = const [],
    this.lineups = DefaultIcfData.lineups,
    this.isInitialized = false,
    this.isRemoteConnected = false,
    this.lastError,
  });

  final List<RosterPlayer> roster;
  final List<ScheduleGame> schedule;
  final List<SkillItem> skills;
  final List<RuleItem> rules;
  final List<TacticItem> tactics;
  final List<LineupQuarter> lineups;
  final bool isInitialized;
  final bool isRemoteConnected;
  final String? lastError;

  IcfSnapshot copyWith({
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
    return IcfSnapshot(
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
