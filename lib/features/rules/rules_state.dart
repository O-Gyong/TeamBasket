import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/domain.dart';

/// 경기 규칙 탭 MVI 단일 불변 UI 상태.
class RulesState extends Equatable {
  const RulesState({required this.rules, required this.isSaving});

  final List<RuleItem> rules;
  final bool isSaving;

  RulesState copyWith({List<RuleItem>? rules, bool? isSaving}) {
    return RulesState(
      rules: rules ?? this.rules,
      isSaving: isSaving ?? this.isSaving,
    );
  }

  @override
  List<Object?> get props => [rules, isSaving];
}
