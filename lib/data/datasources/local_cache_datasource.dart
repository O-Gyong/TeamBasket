import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:team_basket/domain/entities/team_data_key.dart';

/// `SharedPreferences` 기반 오프라인 우선 로컬 캐시 데이터소스 (팀별 분리).
///
/// 키 규칙 (`docs/team-data-design.md` 9장):
/// - `tb_current_team`: 마지막으로 연 팀 ID
/// - `tb_<teamId>_<collection>`: 팀·컬렉션별 항목 JSON 배열
/// - `tb_<teamId>_team`: 팀 문서 사본과 내 역할
///
/// 레거시 웹 키 `hoop_<key>`는 읽거나 쓰지 않습니다.
class LocalCacheDataSource {
  LocalCacheDataSource({this._prefs});

  static const String lastTeamKey = 'tb_current_team';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  /// [teamId] 팀 캐시 키의 공통 접두어.
  static String teamPrefix(String teamId) => 'tb_${teamId}_';

  /// [teamId] 팀 [key] 컬렉션의 캐시 키.
  static String itemsKey(String teamId, TeamDataKey key) =>
      '${teamPrefix(teamId)}${key.collection}';

  Future<List<Map<String, dynamic>>?> readItems(
    String teamId,
    TeamDataKey key,
  ) async {
    final store = await _instance();
    final raw = store.getString(itemsKey(teamId, key));
    if (raw == null || raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeItems(
    String teamId,
    TeamDataKey key,
    List<Map<String, dynamic>> items,
  ) async {
    final store = await _instance();
    await store.setString(itemsKey(teamId, key), jsonEncode(items));
  }

  /// [teamId] 팀 문서 사본 캐시 키 (`tb_<teamId>_team`, #19).
  static String teamInfoKey(String teamId) => '${teamPrefix(teamId)}team';

  /// 팀 문서 사본과 내 역할 (`{ team: {...}, myRole: 'owner' }`). 없으면 `null`.
  Future<Map<String, dynamic>?> readTeamInfo(String teamId) async {
    final store = await _instance();
    final raw = store.getString(teamInfoKey(teamId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> writeTeamInfo(String teamId, Map<String, dynamic> info) async {
    final store = await _instance();
    await store.setString(teamInfoKey(teamId), jsonEncode(info));
  }

  Future<String?> readLastTeamId() async {
    final store = await _instance();
    final id = store.getString(lastTeamKey)?.trim();
    return (id == null || id.isEmpty) ? null : id;
  }

  Future<void> writeLastTeamId(String teamId) async {
    final store = await _instance();
    await store.setString(lastTeamKey, teamId);
  }

  /// [teamId] 팀의 캐시를 모두 지우고, 마지막 팀 기록이 이 팀이면 함께 지웁니다.
  Future<void> clearTeam(String teamId) async {
    final store = await _instance();
    final prefix = teamPrefix(teamId);
    for (final key in store.getKeys().where((k) => k.startsWith(prefix))) {
      await store.remove(key);
    }
    if (store.getString(lastTeamKey) == teamId) {
      await store.remove(lastTeamKey);
    }
  }
}
