import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/domain.dart';

/// 대회 일정 탭 MVI 단일 불변 UI 상태.
class ScheduleState extends Equatable {
  const ScheduleState({
    required this.allGames,
    required this.filteredGames,
    required this.activeFilter,
    required this.isSaving,
  });

  final List<ScheduleGame> allGames;
  final List<ScheduleGame> filteredGames;
  final ScheduleFilter activeFilter;
  final bool isSaving;

  ScheduleState copyWith({
    List<ScheduleGame>? allGames,
    List<ScheduleGame>? filteredGames,
    ScheduleFilter? activeFilter,
    bool? isSaving,
  }) {
    return ScheduleState(
      allGames: allGames ?? this.allGames,
      filteredGames: filteredGames ?? this.filteredGames,
      activeFilter: activeFilter ?? this.activeFilter,
      isSaving: isSaving ?? this.isSaving,
    );
  }

  @override
  List<Object?> get props => [allGames, filteredGames, activeFilter, isSaving];
}
