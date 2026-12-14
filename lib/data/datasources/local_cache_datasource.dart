import 'dart:convert';

import 'package:team_basket/domain/entities/default_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `SharedPreferences` 기반 오프라인 우선 로컬 캐시 데이터소스.
/// 기존 웹 `localStorage` 키(`hoop_<key>`)와 동일한 키 네이밍을 사용합니다.
class LocalCacheDataSource {
  LocalCacheDataSource({this._prefs});

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<List<Map<String, dynamic>>?> readItems(IcfDataKey key) async {
    final store = await _instance();
    final raw = store.getString(key.cacheKey);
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
    IcfDataKey key,
    List<Map<String, dynamic>> items,
  ) async {
    final store = await _instance();
    await store.setString(key.cacheKey, jsonEncode(items));
  }
}
