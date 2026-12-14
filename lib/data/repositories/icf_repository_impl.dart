import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:team_basket/data/datasources/firestore_remote_datasource.dart';
import 'package:team_basket/data/datasources/local_cache_datasource.dart';
import 'package:team_basket/domain/entities/entities.dart';
import 'package:team_basket/domain/repositories/icf_repository.dart';

/// [IcfRepository]의 실구현체.
///
/// 오프라인 우선(`LocalCacheDataSource`) 로드 + Firestore `icf-data/*` 실시간 동기화를
/// 단일 불변 [IcfSnapshot] 스트림으로 제공합니다.
class IcfRepositoryImpl implements IcfRepository {
  IcfRepositoryImpl({
    LocalCacheDataSource? cacheDataSource,
    IcfRemoteDataSource? remoteDataSource,
  }) : _cache = cacheDataSource ?? LocalCacheDataSource(),
       _remote = remoteDataSource;

  final LocalCacheDataSource _cache;
  final IcfRemoteDataSource? _remote;

  final StreamController<IcfSnapshot> _snapshotController =
      StreamController<IcfSnapshot>.broadcast();
  final Map<IcfDataKey, StreamSubscription<List<Map<String, dynamic>>?>>
  _subscriptions = {};

  IcfSnapshot _snapshot = const IcfSnapshot();

  @override
  IcfSnapshot get currentSnapshot => _snapshot;

  @override
  Stream<IcfSnapshot> watchSnapshot() => _snapshotController.stream;

  void _emit(IcfSnapshot next) {
    _snapshot = next;
    if (!_snapshotController.isClosed) {
      _snapshotController.add(next);
    }
  }

  @override
  Future<void> loadCache() async {
    var next = _snapshot;
    for (final key in IcfDataKey.values) {
      final cached = await _cache.readItems(key);
      if (cached != null) {
        next = _applyRawItems(next, key, cached);
      }
    }
    _emit(next);
  }

  @override
  Future<void> initialize() async {
    await loadCache();
    _emit(_snapshot.copyWith(isInitialized: true));

    final remote = _remote;
    if (remote == null) {
      _emit(_snapshot.copyWith(isRemoteConnected: false));
      return;
    }

    await _cancelSubscriptions();

    var anySucceeded = false;
    for (final key in IcfDataKey.values) {
      try {
        final remoteItems = await remote.getDocumentItems(key);
        if (remoteItems != null) {
          _emit(_applyRawItems(_snapshot, key, remoteItems));
          await _cache.writeItems(key, sanitizeItemsForFirestore(remoteItems));
        } else {
          final defaults = DefaultIcfData.defaultJsonItems(key);
          _emit(_applyRawItems(_snapshot, key, defaults));
          await remote.setDocumentItems(key, defaults);
          await _cache.writeItems(key, defaults);
        }
        anySucceeded = true;
      } catch (e) {
        final message = "'${key.docId}' 불러오기 실패: $e";
        debugPrint(message);
        _emit(_snapshot.copyWith(lastError: message));
      }

      _subscriptions[key] = remote
          .watchDocumentItems(key)
          .listen(
            (items) {
              if (items == null) return;
              final updated = _applyRawItems(
                _snapshot,
                key,
                items,
              ).copyWith(isRemoteConnected: true, clearError: true);
              _emit(updated);
              unawaited(
                _cache.writeItems(key, sanitizeItemsForFirestore(items)),
              );
            },
            onError: (Object err) {
              final message = "'${key.docId}' 실시간 동기화 오류: $err";
              debugPrint(message);
              _emit(_snapshot.copyWith(lastError: message));
            },
          );
    }

    _emit(_snapshot.copyWith(isRemoteConnected: anySucceeded));
  }

  @override
  Future<void> saveRoster(List<RosterPlayer> items) {
    final immutable = List<RosterPlayer>.unmodifiable(items);
    _emit(_snapshot.copyWith(roster: immutable));
    return _persist(
      IcfDataKey.roster,
      immutable.map((e) => e.toFirestoreJson()).toList(growable: false),
    );
  }

  @override
  Future<void> saveSchedule(List<ScheduleGame> items) {
    final immutable = List<ScheduleGame>.unmodifiable(items);
    _emit(_snapshot.copyWith(schedule: immutable));
    return _persist(
      IcfDataKey.schedule,
      immutable.map((e) => e.toFirestoreJson()).toList(growable: false),
    );
  }

  @override
  Future<void> saveSkills(List<SkillItem> items) {
    final immutable = List<SkillItem>.unmodifiable(items);
    _emit(_snapshot.copyWith(skills: immutable));
    return _persist(
      IcfDataKey.skills,
      immutable.map((e) => e.toFirestoreJson()).toList(growable: false),
    );
  }

  @override
  Future<void> saveRules(List<RuleItem> items) {
    final immutable = List<RuleItem>.unmodifiable(items);
    _emit(_snapshot.copyWith(rules: immutable));
    return _persist(
      IcfDataKey.rules,
      immutable.map((e) => e.toFirestoreJson()).toList(growable: false),
    );
  }

  @override
  Future<void> saveTactics(List<TacticItem> items) {
    final immutable = List<TacticItem>.unmodifiable(items);
    _emit(_snapshot.copyWith(tactics: immutable));
    return _persist(
      IcfDataKey.tactics,
      immutable.map((e) => e.toFirestoreJson()).toList(growable: false),
    );
  }

  @override
  Future<void> saveLineups(List<LineupQuarter> items) {
    final immutable = List<LineupQuarter>.unmodifiable(items);
    _emit(_snapshot.copyWith(lineups: immutable));
    return _persist(
      IcfDataKey.lineups,
      immutable.map((e) => e.toFirestoreJson()).toList(growable: false),
    );
  }

  @override
  Future<void> resetAllData() async {
    for (final key in IcfDataKey.values) {
      final defaults = DefaultIcfData.defaultJsonItems(key);
      _emit(_applyRawItems(_snapshot, key, defaults));
      await _persist(key, defaults);
    }
  }

  Future<void> _persist(
    IcfDataKey key,
    List<Map<String, dynamic>> rawItems,
  ) async {
    final sanitized = sanitizeItemsForFirestore(rawItems);
    await _cache.writeItems(key, sanitized);

    final remote = _remote;
    if (remote == null) return;

    try {
      await remote.setDocumentItems(key, sanitized);
      _emit(_snapshot.copyWith(isRemoteConnected: true, clearError: true));
    } catch (e) {
      final message = "'${key.docId}' 저장 실패: $e";
      debugPrint(message);
      _emit(_snapshot.copyWith(lastError: message));
    }
  }

  IcfSnapshot _applyRawItems(
    IcfSnapshot base,
    IcfDataKey key,
    List<Map<String, dynamic>> items,
  ) {
    return switch (key) {
      IcfDataKey.roster => base.copyWith(
        roster: List.unmodifiable(items.map(RosterPlayer.fromJson)),
      ),
      IcfDataKey.schedule => base.copyWith(
        schedule: List.unmodifiable(items.map(ScheduleGame.fromJson)),
      ),
      IcfDataKey.skills => base.copyWith(
        skills: List.unmodifiable(items.map(SkillItem.fromJson)),
      ),
      IcfDataKey.rules => base.copyWith(
        rules: List.unmodifiable(items.map(RuleItem.fromJson)),
      ),
      IcfDataKey.tactics => base.copyWith(
        tactics: List.unmodifiable(items.map(TacticItem.fromJson)),
      ),
      IcfDataKey.lineups => base.copyWith(
        lineups: List.unmodifiable(items.map(LineupQuarter.fromJson)),
      ),
    };
  }

  Future<void> _cancelSubscriptions() async {
    for (final sub in _subscriptions.values) {
      await sub.cancel();
    }
    _subscriptions.clear();
  }

  @override
  Future<void> dispose() async {
    await _cancelSubscriptions();
    await _snapshotController.close();
  }
}
