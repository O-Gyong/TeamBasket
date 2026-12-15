import 'package:team_basket/core/layout/nav_tab.dart';
import 'package:team_basket/domain/domain.dart';

/// '더보기' 탭 사용자 액션 및 시스템 이벤트.
sealed class MoreIntent {
  const MoreIntent();
}

/// 화면 진입 시 초기 스냅샷 로드 및 스트림 구독 시작.
final class MoreStarted extends MoreIntent {
  const MoreStarted();
}

/// Repository 스냅샷 변경 수신.
final class MoreSnapshotUpdated extends MoreIntent {
  const MoreSnapshotUpdated(this.snapshot);

  final TeamSnapshot snapshot;
}

/// 하위 메뉴(스킬 / 경기 규칙) 선택.
final class MoreOpenTabRequested extends MoreIntent {
  const MoreOpenTabRequested(this.tab);

  final IcfTab tab;
}
