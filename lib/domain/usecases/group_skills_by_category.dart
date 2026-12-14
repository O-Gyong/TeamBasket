import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/entities/skill_item.dart';

/// 카테고리별 스킬 그룹 모델.
class SkillCategoryGroup extends Equatable {
  const SkillCategoryGroup({required this.category, required this.items});

  final String category;
  final List<SkillItem> items;

  @override
  List<Object?> get props => [category, items];
}

/// 스킬 목록을 카테고리 등장 순서대로 그룹화하는 도메인 UseCase
/// (`js/ui.js` `renderSkillsList` 1:1 매핑).
class GroupSkillsByCategory {
  const GroupSkillsByCategory();

  List<SkillCategoryGroup> call(List<SkillItem> skills) {
    final grouped = <String, List<SkillItem>>{};
    for (final skill in skills) {
      final key = skill.category.trim().isEmpty ? '기타' : skill.category.trim();
      grouped.putIfAbsent(key, () => <SkillItem>[]).add(skill);
    }

    return grouped.entries
        .map(
          (entry) => SkillCategoryGroup(
            category: entry.key,
            items: List<SkillItem>.unmodifiable(entry.value),
          ),
        )
        .toList(growable: false);
  }
}

/// 사용자가 입력한 외부 참고 링크 문자열을 안전하게 `Uri`로 정규화합니다.
Uri? normalizeExternalLink(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+\-.]*://').hasMatch(trimmed);
  final candidate = hasScheme ? trimmed : 'https://$trimmed';
  final uri = Uri.tryParse(candidate);
  if (uri == null || uri.host.isEmpty) return null;
  return uri;
}
