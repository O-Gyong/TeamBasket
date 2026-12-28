import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/entities/team_data_key.dart';

/// Firestore `teams/{teamId}/schedule` 항목 도메인 엔티티.
class ScheduleGame extends Equatable implements TeamDataItem {
  const ScheduleGame({
    required this.id,
    required this.opponent,
    required this.date,
    this.time = '',
    this.location = '',
    this.participants = '',
    this.finished = false,
    this.ourScore,
    this.oppScore,
  });

  @override
  final String id;

  @override
  TeamDataKey get dataKey => TeamDataKey.schedule;
  final String opponent;

  /// `YYYY-MM-DD` 형식 문자열.
  final String date;

  /// `HH:mm~HH:mm` 또는 단일 시간 문자열.
  final String time;
  final String location;

  /// 쉼표로 구분된 참여 선수 문자열.
  final String participants;
  final bool finished;
  final int? ourScore;
  final int? oppScore;

  static int? _parseNullableInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }

  factory ScheduleGame.fromJson(Map<String, dynamic> json) {
    return ScheduleGame(
      id: json['id']?.toString() ?? '',
      opponent: json['opponent']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      time: json['time']?.toString() ?? '',
      location: json['location']?.toString() ?? '',
      participants: json['participants']?.toString() ?? '',
      finished: json['finished'] == true,
      ourScore: _parseNullableInt(json['ourScore']),
      oppScore: _parseNullableInt(json['oppScore']),
    );
  }

  @override
  Map<String, dynamic> toFirestoreJson() {
    return <String, dynamic>{
      'id': id,
      'opponent': opponent,
      'date': date,
      'time': time,
      'location': location,
      'participants': participants,
      'finished': finished,
      'ourScore': ourScore,
      'oppScore': oppScore,
    };
  }

  ScheduleGame copyWith({
    String? id,
    String? opponent,
    String? date,
    String? time,
    String? location,
    String? participants,
    bool? finished,
    int? ourScore,
    int? oppScore,
    bool clearScores = false,
  }) {
    return ScheduleGame(
      id: id ?? this.id,
      opponent: opponent ?? this.opponent,
      date: date ?? this.date,
      time: time ?? this.time,
      location: location ?? this.location,
      participants: participants ?? this.participants,
      finished: finished ?? this.finished,
      ourScore: clearScores ? null : (ourScore ?? this.ourScore),
      oppScore: clearScores ? null : (oppScore ?? this.oppScore),
    );
  }

  @override
  List<Object?> get props => [
    id,
    opponent,
    date,
    time,
    location,
    participants,
    finished,
    ourScore,
    oppScore,
  ];
}
