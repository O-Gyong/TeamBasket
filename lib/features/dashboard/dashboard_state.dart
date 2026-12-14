import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/usecases/compute_dashboard_summary.dart';

/// 대시보드 MVI 단일 불변 UI 상태.
class DashboardState extends Equatable {
  const DashboardState({
    required this.summary,
    required this.isRemoteConnected,
    required this.referenceNow,
  });

  final DashboardSummary summary;
  final bool isRemoteConnected;
  final DateTime referenceNow;

  DashboardState copyWith({
    DashboardSummary? summary,
    bool? isRemoteConnected,
    DateTime? referenceNow,
  }) {
    return DashboardState(
      summary: summary ?? this.summary,
      isRemoteConnected: isRemoteConnected ?? this.isRemoteConnected,
      referenceNow: referenceNow ?? this.referenceNow,
    );
  }

  @override
  List<Object?> get props => [summary, isRemoteConnected, referenceNow];
}
