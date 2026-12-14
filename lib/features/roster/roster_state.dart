import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/domain.dart';

/// 팀 로스터 탭 MVI 단일 불변 UI 상태.
class RosterState extends Equatable {
  const RosterState({
    required this.players,
    required this.lineups,
    required this.isUploading,
  });

  final List<RosterPlayer> players;
  final List<LineupQuarter> lineups;
  final bool isUploading;

  RosterState copyWith({
    List<RosterPlayer>? players,
    List<LineupQuarter>? lineups,
    bool? isUploading,
  }) {
    return RosterState(
      players: players ?? this.players,
      lineups: lineups ?? this.lineups,
      isUploading: isUploading ?? this.isUploading,
    );
  }

  @override
  List<Object?> get props => [players, lineups, isUploading];
}
