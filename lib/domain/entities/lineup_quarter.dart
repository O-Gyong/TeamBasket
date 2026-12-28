import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/entities/team_data_key.dart';

/// Firestore `teams/{teamId}/lineups` 항목 도메인 엔티티.
class LineupQuarter extends Equatable implements TeamDataItem {
  const LineupQuarter({
    required this.id,
    required this.quarter,
    this.players = '',
  });

  @override
  final String id;

  @override
  TeamDataKey get dataKey => TeamDataKey.lineups;
  final String quarter;
  final String players;

  factory LineupQuarter.fromJson(Map<String, dynamic> json) {
    return LineupQuarter(
      id: json['id']?.toString() ?? '',
      quarter: json['quarter']?.toString() ?? '',
      players: json['players']?.toString() ?? '',
    );
  }

  @override
  Map<String, dynamic> toFirestoreJson() {
    return <String, dynamic>{'id': id, 'quarter': quarter, 'players': players};
  }

  LineupQuarter copyWith({String? id, String? quarter, String? players}) {
    return LineupQuarter(
      id: id ?? this.id,
      quarter: quarter ?? this.quarter,
      players: players ?? this.players,
    );
  }

  @override
  List<Object?> get props => [id, quarter, players];
}
