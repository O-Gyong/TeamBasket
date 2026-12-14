import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/entities/schedule_game.dart';
import 'package:team_basket/domain/usecases/compute_dashboard_summary.dart';

/// 대회 일정 필터 유형 (`index.html` `.filter-btn` 1:1 매핑).
enum ScheduleFilter {
  all('전체 일정'),
  upcoming('예정된 경기'),
  finished('종료된 경기');

  const ScheduleFilter(this.label);

  final String label;
}

/// 경기 결과/상태 배지 종류 (`js/ui.js` `renderScheduleList` 1:1 매핑).
enum GameStatusBadge {
  upcoming('예정'),
  win('WIN'),
  lose('LOSE'),
  draw('종료');

  const GameStatusBadge(this.label);

  final String label;
}

/// 장소 문자열(`장소명 (주소)`) 파싱 결과 및 네이버 지도 검색 URI.
class ParsedLocation extends Equatable {
  const ParsedLocation({
    required this.name,
    required this.address,
    required this.mapQuery,
  });

  final String name;
  final String address;
  final String mapQuery;

  bool get hasAddress => address.isNotEmpty;

  bool get isEmpty => name.isEmpty && address.isEmpty;

  Uri? get naverMapSearchUri {
    final query = mapQuery.trim();
    if (query.isEmpty) return null;
    return Uri.parse(
      'https://map.naver.com/v5/search/${Uri.encodeComponent(query)}',
    );
  }

  @override
  List<Object?> get props => [name, address, mapQuery];
}

/// 경기 상태 배지를 계산합니다 (`WIN` / `LOSE` / `종료` / `예정`).
GameStatusBadge resolveGameStatusBadge(ScheduleGame game) {
  if (!game.finished) return GameStatusBadge.upcoming;
  if (game.ourScore == null || game.oppScore == null) {
    return GameStatusBadge.draw;
  }
  if (game.ourScore! > game.oppScore!) return GameStatusBadge.win;
  if (game.ourScore! == game.oppScore!) return GameStatusBadge.draw;
  return GameStatusBadge.lose;
}

/// `장소명 (주소)` 형식의 장소 문자열을 분리하고 네이버 지도 검색 쿼리를 생성합니다.
ParsedLocation parseGameLocation(String rawLocation) {
  final trimmed = rawLocation.trim();
  if (trimmed.isEmpty) {
    return const ParsedLocation(name: '', address: '', mapQuery: '');
  }

  final match = RegExp(r'^(.*?)\s*\((.*?)\)$').firstMatch(trimmed);
  if (match != null) {
    final name = match.group(1)!.trim();
    final address = match.group(2)!.trim();
    return ParsedLocation(
      name: name,
      address: address,
      mapQuery: address.isNotEmpty ? address : name,
    );
  }

  return ParsedLocation(name: trimmed, address: '', mapQuery: trimmed);
}

/// 쉼표 구분 참가자 문자열을 파싱해 가나다순으로 정렬된 목록을 반환합니다.
List<String> parseParticipants(String rawParticipants) {
  final trimmed = rawParticipants.trim();
  if (trimmed.isEmpty || trimmed == '참가자 미정') {
    return const [];
  }
  final list =
      trimmed
          .split(',')
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty)
          .toList()
        ..sort((a, b) => a.compareTo(b));
  return List.unmodifiable(list);
}

/// `HH:mm~HH:mm` 문자열을 시작/종료 시간 쌍으로 분리합니다.
(String start, String end) splitTimeRange(String rawTime) {
  final trimmed = rawTime.trim();
  if (trimmed.isEmpty) return ('', '');
  if (trimmed.contains('~')) {
    final parts = trimmed.split('~');
    return (parts[0].trim(), parts.length > 1 ? parts[1].trim() : '');
  }
  return (trimmed, '');
}

/// 시작/종료 시간을 원본 포맷(`HH:mm~HH:mm`)으로 결합합니다.
String formatTimeRange(String start, String end) {
  final s = start.trim();
  final e = end.trim();
  if (s.isNotEmpty && e.isNotEmpty) return '$s~$e';
  return s.isNotEmpty ? s : e;
}

/// 지난 경기 자동 종료 결과.
class AutoFinishResult extends Equatable {
  const AutoFinishResult({required this.games, required this.changed});

  final List<ScheduleGame> games;
  final bool changed;

  @override
  List<Object?> get props => [games, changed];
}

/// 날짜가 지난 미종료 경기를 자동으로 `finished = true` 처리하는 도메인 UseCase
/// (`js/ui.js` `autoFinishPastGames` 1:1 매핑).
class AutoFinishPastGames {
  const AutoFinishPastGames();

  AutoFinishResult call(List<ScheduleGame> games, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final todayMidnight = DateTime(ref.year, ref.month, ref.day);
    var changed = false;

    final updated = games
        .map((game) {
          if (game.finished) return game;
          final parsed = parseScheduleDate(game.date);
          if (parsed == null) return game;
          final gameEndOfDay = DateTime(
            parsed.year,
            parsed.month,
            parsed.day,
            23,
            59,
            59,
            999,
          );
          if (gameEndOfDay.isBefore(todayMidnight)) {
            changed = true;
            return game.copyWith(finished: true);
          }
          return game;
        })
        .toList(growable: false);

    return AutoFinishResult(games: updated, changed: changed);
  }
}

/// 일정 필터링(전체/예정/종료) 및 날짜 내림차순 정렬 도메인 UseCase
/// (`js/ui.js` `renderScheduleList` 1:1 매핑).
class FilterAndSortSchedule {
  const FilterAndSortSchedule();

  List<ScheduleGame> call(
    List<ScheduleGame> games, {
    required ScheduleFilter filter,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final todayMidnight = DateTime(ref.year, ref.month, ref.day);

    final filtered = switch (filter) {
      ScheduleFilter.all => List<ScheduleGame>.from(games),
      ScheduleFilter.upcoming =>
        games.where((g) => isUpcomingGame(g, todayMidnight)).toList(),
      ScheduleFilter.finished => games.where((g) => g.finished).toList(),
    };

    filtered.sort((a, b) {
      final da = parseScheduleDate(a.date);
      final db = parseScheduleDate(b.date);
      if (da == null && db == null) return b.date.compareTo(a.date);
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da);
    });

    return List.unmodifiable(filtered);
  }
}
