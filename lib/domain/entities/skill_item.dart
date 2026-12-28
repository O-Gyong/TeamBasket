import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/entities/team_data_key.dart';
import 'package:team_basket/domain/entities/media_item.dart';

/// Firestore `teams/{teamId}/skills` 항목 도메인 엔티티.
class SkillItem extends Equatable implements TeamDataItem {
  const SkillItem({
    required this.id,
    required this.category,
    required this.name,
    this.desc = '',
    this.checked = false,
    this.links = const [],
    this.media = const [],
  });

  @override
  final String id;

  @override
  TeamDataKey get dataKey => TeamDataKey.skills;
  final String category;
  final String name;
  final String desc;
  final bool checked;
  final List<String> links;
  final List<MediaItem> media;

  static List<String> _parseLinks(Map<String, dynamic> json) {
    final rawLinks = json['links'];
    if (rawLinks is List) {
      final list = rawLinks
          .map((e) => e?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
      if (list.isNotEmpty) return list;
    }
    final legacyLink = json['link']?.toString().trim() ?? '';
    if (legacyLink.isNotEmpty) return [legacyLink];
    return const [];
  }

  factory SkillItem.fromJson(Map<String, dynamic> json) {
    final rawCategory = json['category']?.toString().trim() ?? '';
    return SkillItem(
      id: json['id']?.toString() ?? '',
      category: rawCategory.isNotEmpty ? rawCategory : '기타',
      name: json['name']?.toString() ?? '',
      desc: json['desc']?.toString() ?? '',
      checked: json['checked'] == true,
      links: _parseLinks(json),
      media: MediaItem.listFromJson(json['media']),
    );
  }

  @override
  Map<String, dynamic> toFirestoreJson() {
    return <String, dynamic>{
      'id': id,
      'category': category,
      'name': name,
      'desc': desc,
      'checked': checked,
      'links': links,
      'media': MediaItem.sanitizeListForFirestore(media),
    };
  }

  SkillItem copyWith({
    String? id,
    String? category,
    String? name,
    String? desc,
    bool? checked,
    List<String>? links,
    List<MediaItem>? media,
  }) {
    return SkillItem(
      id: id ?? this.id,
      category: category ?? this.category,
      name: name ?? this.name,
      desc: desc ?? this.desc,
      checked: checked ?? this.checked,
      links: links ?? this.links,
      media: media ?? this.media,
    );
  }

  @override
  List<Object?> get props => [id, category, name, desc, checked, links, media];
}
