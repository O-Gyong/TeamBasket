import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/entities/team_data_key.dart';
import 'package:team_basket/domain/entities/media_item.dart';

/// Firestore `teams/{teamId}/roster` 항목 도메인 엔티티.
class RosterPlayer extends Equatable implements TeamDataItem {
  const RosterPlayer({
    required this.id,
    required this.name,
    this.number = '',
    this.position = '',
    this.height = '',
    this.strengths = '',
    this.media = const [],
  });

  @override
  final String id;

  @override
  TeamDataKey get dataKey => TeamDataKey.roster;
  final String name;
  final String number;
  final String position;
  final String height;
  final String strengths;
  final List<MediaItem> media;

  factory RosterPlayer.fromJson(Map<String, dynamic> json) {
    return RosterPlayer(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      number: json['number']?.toString() ?? '',
      position: json['position']?.toString() ?? '',
      height: json['height']?.toString() ?? '',
      strengths: json['strengths']?.toString() ?? '',
      media: MediaItem.listFromJson(json['media']),
    );
  }

  @override
  Map<String, dynamic> toFirestoreJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'number': number,
      'position': position,
      'height': height,
      'strengths': strengths,
      'media': MediaItem.sanitizeListForFirestore(media),
    };
  }

  RosterPlayer copyWith({
    String? id,
    String? name,
    String? number,
    String? position,
    String? height,
    String? strengths,
    List<MediaItem>? media,
  }) {
    return RosterPlayer(
      id: id ?? this.id,
      name: name ?? this.name,
      number: number ?? this.number,
      position: position ?? this.position,
      height: height ?? this.height,
      strengths: strengths ?? this.strengths,
      media: media ?? this.media,
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    number,
    position,
    height,
    strengths,
    media,
  ];
}
