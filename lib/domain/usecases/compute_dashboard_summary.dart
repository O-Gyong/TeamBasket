import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/entities/entities.dart';

const List<String> _koreanWeekdays = ['월', '화', '수', '목', '금', '토', '일'];

/// `YYYY-MM-DD` 문자열을 로컬 자정 `DateTime`으로 안전하게 파싱합니다.
DateTime? parseScheduleDate(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final match = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(trimmed);
  if (match != null) {
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year != null && month != null && day != null) {
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        return DateTime(year, month, day);
      }
    }
  }

  final fallback = DateTime.tryParse(trimmed);
  if (fallback == null) return null;
  return DateTime(fallback.year, fallback.month, fallback.day);
}

/// 한국어 요일 한 글자 (`월`~`일`)를 반환합니다.
String koreanWeekday(DateTime date) => _koreanWeekdays[date.weekday - 1];

/// 오늘(`now`) 기준으로 예정된(미종료 & 오늘 이후) 경기인지 판별합니다.
bool isUpcomingGame(ScheduleGame game, DateTime now) {
  if (game.finished) return false;
  final parsed = parseScheduleDate(game.date);
  if (parsed == null) return false;
  final endOfGameDay = DateTime(
    parsed.year,
    parsed.month,
    parsed.day,
    23,
    59,
    59,
    999,
  );
  return !endOfGameDay.isBefore(now);
}

/// 오늘 자정 기준으로 경기 날짜까지 남은 일수(`0`이면 D-Day)를 계산합니다.
int? daysUntilGame(ScheduleGame game, DateTime now) {
  final parsed = parseScheduleDate(game.date);
  if (parsed == null) return null;
  final todayMidnight = DateTime(now.year, now.month, now.day);
  final gameMidnight = DateTime(parsed.year, parsed.month, parsed.day);
  return gameMidnight.difference(todayMidnight).inDays;
}

/// D-Day 배지 문구 (`D-Day` 또는 `D-N`).
String formatDDayLabel(int diffDays) {
  if (diffDays <= 0) return 'D-Day';
  return 'D-$diffDays';
}

/// 대시보드 집계 불변 도메인 모델.
class DashboardSummary extends Equatable {
  const DashboardSummary({
    required this.upcomingGames,
    required this.upcomingTop3,
    required this.recentTacticsTop3,
    required this.totalGamesCount,
    required this.rosterCount,
    required this.nextGame,
    required this.nextGameDiffDays,
    required this.nextGameDate,
  });

  const DashboardSummary.empty()
    : upcomingGames = const [],
      upcomingTop3 = const [],
      recentTacticsTop3 = const [],
      totalGamesCount = 0,
      rosterCount = 0,
      nextGame = null,
      nextGameDiffDays = null,
      nextGameDate = null;

  final List<ScheduleGame> upcomingGames;
  final List<ScheduleGame> upcomingTop3;
  final List<TacticItem> recentTacticsTop3;
  final int totalGamesCount;
  final int rosterCount;
  final ScheduleGame? nextGame;
  final int? nextGameDiffDays;
  final DateTime? nextGameDate;

  int get upcomingCount => upcomingGames.length;

  /// 히어로 배너 부제목 문구 (`js/ui.js` `updateHeroCountdown` 1:1 매핑).
  String get heroSubtitle {
    final game = nextGame;
    if (game == null || nextGameDiffDays == null) {
      return '대회나 연습경기가 있다면 경기 일정을 추가하여 카운트다운을 가동하세요!';
    }
    final participantsText = game.participants.trim().isEmpty
        ? '미정'
        : game.participants.trim();
    final locationText = game.location.trim().isEmpty
        ? '미정'
        : game.location.trim();
    final timeText = game.time.trim().isEmpty ? '미정' : game.time.trim();

    if (nextGameDiffDays == 0) {
      return '장소: $locationText | 시간: $timeText | 참가자: $participantsText';
    }
    final weekday = nextGameDate != null
        ? '(${koreanWeekday(nextGameDate!)})'
        : '';
    return '장소: $locationText | 일시: ${game.date}$weekday $timeText | 참가자: $participantsText';
  }

  @override
  List<Object?> get props => [
    upcomingGames,
    upcomingTop3,
    recentTacticsTop3,
    totalGamesCount,
    rosterCount,
    nextGame,
    nextGameDiffDays,
    nextGameDate,
  ];
}

/// 대시보드 요약(D-Day, 다가오는 경기 3건, 최근 전술 3건, 통계)을 계산하는 순수 도메인 UseCase.
class ComputeDashboardSummary {
  const ComputeDashboardSummary();

  DashboardSummary call({
    required List<ScheduleGame> schedule,
    required List<RosterPlayer> roster,
    required List<TacticItem> tactics,
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    final upcoming =
        schedule.where((g) => isUpcomingGame(g, reference)).toList()
          ..sort((a, b) {
            final da = parseScheduleDate(a.date);
            final db = parseScheduleDate(b.date);
            if (da == null && db == null) return 0;
            if (da == null) return 1;
            if (db == null) return -1;
            return da.compareTo(db);
          });

    final next = upcoming.isNotEmpty ? upcoming.first : null;
    final nextDate = next != null ? parseScheduleDate(next.date) : null;
    final nextDiff = next != null ? daysUntilGame(next, reference) : null;

    return DashboardSummary(
      upcomingGames: List.unmodifiable(upcoming),
      upcomingTop3: List.unmodifiable(upcoming.take(3)),
      recentTacticsTop3: List.unmodifiable(tactics.reversed.take(3)),
      totalGamesCount: schedule.length,
      rosterCount: roster.length,
      nextGame: next,
      nextGameDiffDays: nextDiff,
      nextGameDate: nextDate,
    );
  }
}
