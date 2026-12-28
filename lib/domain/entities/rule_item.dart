import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/entities/team_data_key.dart';

/// Firestore `teams/{teamId}/rules` 항목 도메인 엔티티.
class RuleItem extends Equatable implements TeamDataItem {
  const RuleItem({required this.id, required this.title, this.desc = ''});

  @override
  final String id;

  @override
  TeamDataKey get dataKey => TeamDataKey.rules;
  final String title;
  final String desc;

  factory RuleItem.fromJson(Map<String, dynamic> json) {
    return RuleItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      desc: json['desc']?.toString() ?? '',
    );
  }

  @override
  Map<String, dynamic> toFirestoreJson() {
    return <String, dynamic>{'id': id, 'title': title, 'desc': desc};
  }

  RuleItem copyWith({String? id, String? title, String? desc}) {
    return RuleItem(
      id: id ?? this.id,
      title: title ?? this.title,
      desc: desc ?? this.desc,
    );
  }

  @override
  List<Object?> get props => [id, title, desc];
}
