import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/domain.dart';

/// 스킬 탭 MVI 단일 불변 UI 상태.
class SkillsState extends Equatable {
  const SkillsState({
    required this.allSkills,
    required this.groups,
    required this.isUploading,
  });

  final List<SkillItem> allSkills;
  final List<SkillCategoryGroup> groups;
  final bool isUploading;

  List<String> get availableCategories =>
      groups.map((g) => g.category).toList(growable: false);

  SkillsState copyWith({
    List<SkillItem>? allSkills,
    List<SkillCategoryGroup>? groups,
    bool? isUploading,
  }) {
    return SkillsState(
      allSkills: allSkills ?? this.allSkills,
      groups: groups ?? this.groups,
      isUploading: isUploading ?? this.isUploading,
    );
  }

  @override
  List<Object?> get props => [allSkills, groups, isUploading];
}
