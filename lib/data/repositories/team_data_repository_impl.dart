import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:team_basket/data/datasources/firestore_team_datasource.dart';
import 'package:team_basket/data/datasources/local_cache_datasource.dart';
import 'package:team_basket/data/repositories/firestore_team_repository.dart'
    show teamFromFirestore;
import 'package:team_basket/domain/entities/entities.dart';
import 'package:team_basket/domain/repositories/team_data_repository.dart';

/// [TeamDataRepository]의 실구현체.
///
/// - 오프라인 우선: 팀을 열면 그 팀의 로컬 캐시(`tb_<teamId>_*`)를 먼저 보여 주고,
///   Firestore `teams/{teamId}/*` 실시간 스트림으로 동기화합니다.
/// - 항목 단위 저장: 화면에 먼저 반영(낙관적 갱신)하고 캐시에 쓴 뒤, 원격 쓰기는 기다리지 않습니다.
///   오프라인이면 Firestore SDK가 쓰기를 보관했다가 다시 연결될 때 보냅니다.
///   원격 쓰기가 거부되면 `lastError`에 남고, 실시간 스트림이 서버 상태로 되돌립니다.
/// - 팀이 열려 있지 않으면(로컬 모드) 메모리에만 반영합니다.
/// - 팀을 열면 팀 문서와 내 멤버 문서도 구독해 스냅샷의 팀 정보·내 역할을 채우고
///   `tb_<teamId>_team`에 캐시합니다 (#19). 항목 작성자(`createdBy`)도 스냅샷에 담습니다.
class TeamDataRepositoryImpl implements TeamDataRepository {
  TeamDataRepositoryImpl({
    LocalCacheDataSource? cacheDataSource,
    TeamRemoteDataSource? remoteDataSource,
    Random? random,
  }) : _cache = cacheDataSource ?? LocalCacheDataSource(),
       _remote = remoteDataSource,
       _random = random ?? Random() {
    _resetRawFromSnapshot();
  }

  final LocalCacheDataSource _cache;
  final TeamRemoteDataSource? _remote;
  final Random _random;

  final StreamController<TeamSnapshot> _snapshotController =
      StreamController<TeamSnapshot>.broadcast();
  final Map<TeamDataKey, StreamSubscription<List<Map<String, dynamic>>>>
  _subscriptions = {};

  /// 팀 문서·내 멤버 문서 구독.
  final List<StreamSubscription<Map<String, dynamic>?>> _metaSubscriptions = [];

  /// 종류별 원본 항목 맵 (`id` → 항목 필드 + `sortOrder`·`createdBy` 등 메타).
  ///
  /// 신규/기존 판별, 정렬 순서 부여, 캐시 저장의 기준입니다.
  final Map<TeamDataKey, Map<String, Map<String, dynamic>>> _raw = {
    for (final key in TeamDataKey.values) key: <String, Map<String, dynamic>>{},
  };

  /// 종류별 엔티티 (`id` → 항목). 스냅샷은 [_raw]의 정렬 순서로 이 객체들을 나열합니다.
  ///
  /// 저장할 때 넘겨받은 객체를 그대로 보관해, Firestore용 정리(업로드 전 미디어 제거)가
  /// 화면 상태에는 영향을 주지 않게 합니다.
  final Map<TeamDataKey, Map<String, TeamDataItem>> _entities = {
    for (final key in TeamDataKey.values) key: <String, TeamDataItem>{},
  };

  TeamSnapshot _snapshot = const TeamSnapshot();
  String? _teamId;
  String? _uid;

  @override
  TeamSnapshot get currentSnapshot => _snapshot;

  @override
  Stream<TeamSnapshot> watchSnapshot() => _snapshotController.stream;

  @override
  String? get currentTeamId => _teamId;

  bool get _canWriteRemote =>
      _remote != null && _teamId != null && _uid != null;

  void _emit(TeamSnapshot next) {
    _snapshot = next;
    if (!_snapshotController.isClosed) {
      _snapshotController.add(next);
    }
  }

  // ---------------------------------------------------------------------------
  // 팀 열기 / 닫기
  // ---------------------------------------------------------------------------

  /// 팀 열기·닫기·복원을 호출 순서대로 하나씩 실행하기 위한 대기열.
  ///
  /// 로그인 직후 로그아웃처럼 호출이 겹쳐도, 앞선 작업이 캐시를 읽는 사이에
  /// 뒤 작업이 끼어들어 상태가 뒤섞이지 않게 합니다.
  Future<void> _sessionQueue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _sessionQueue.then((_) => action());
    _sessionQueue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  @override
  Future<String?> restoreLastTeam() => _serialized(_restoreLastTeam);

  Future<String?> _restoreLastTeam() async {
    if (_teamId != null) return _teamId;
    final teamId = await _cache.readLastTeamId();
    if (teamId == null) return null;
    await _switchToTeam(teamId);
    _emit(_snapshot.copyWith(isInitialized: true));
    return teamId;
  }

  @override
  Future<void> openTeam({required String teamId, required String uid}) =>
      _serialized(() => _openTeam(teamId, uid));

  Future<void> _openTeam(String teamId, String uid) async {
    if (_teamId == teamId && _uid == uid && _subscriptions.isNotEmpty) return;

    await _cancelSubscriptions();
    if (_teamId != teamId) {
      await _switchToTeam(teamId);
    }
    _uid = uid;
    await _cache.writeLastTeamId(teamId);
    _emit(_snapshot.copyWith(isInitialized: true, myUid: uid));

    final remote = _remote;
    if (remote == null) return;

    _metaSubscriptions
      ..add(
        remote
            .watchTeam(teamId)
            .listen(
              (data) => _onRemoteTeam(teamId, data),
              onError: (Object err) => debugPrint('팀 문서 동기화 오류: $err'),
            ),
      )
      ..add(
        remote
            .watchMember(teamId, uid)
            .listen(
              (data) => _onRemoteMember(teamId, data),
              onError: (Object err) => debugPrint('멤버 문서 동기화 오류: $err'),
            ),
      );

    for (final key in TeamDataKey.values) {
      _subscriptions[key] = remote
          .watchItems(teamId, key)
          .listen(
            (items) => _onRemoteItems(teamId, key, items),
            onError: (Object err) {
              final message = "'${key.collection}' 실시간 동기화 오류: $err";
              debugPrint(message);
              _emit(_snapshot.copyWith(lastError: message));
            },
          );
    }
  }

  @override
  Future<void> closeTeam({bool clearCache = false}) =>
      _serialized(() => _closeTeam(clearCache));

  Future<void> _closeTeam(bool clearCache) async {
    await _cancelSubscriptions();
    final teamId = _teamId;
    _teamId = null;
    _uid = null;
    if (clearCache && teamId != null) {
      await _cache.clearTeam(teamId);
    }
    _snapshot = const TeamSnapshot(isInitialized: true);
    _resetRawFromSnapshot();
    _emit(_snapshot);
  }

  /// 메모리 상태를 [teamId] 팀의 빈 상태로 바꾸고 그 팀의 캐시를 불러옵니다.
  Future<void> _switchToTeam(String teamId) async {
    _teamId = teamId;
    _uid = null;
    for (final key in TeamDataKey.values) {
      _raw[key]!.clear();
      _entities[key]!.clear();
    }
    var next = TeamSnapshot.forTeam(teamId);
    for (final key in TeamDataKey.values) {
      final cached = await _cache.readItems(teamId, key);
      if (cached == null) continue;
      _replaceRaw(key, cached);
      next = next.withItems(key, _parseItems(key));
    }
    final info = await _cache.readTeamInfo(teamId);
    final cachedTeam = info?['team'];
    _emit(
      next.copyWith(
        authors: _collectAuthors(),
        team: cachedTeam is Map
            ? teamFromFirestore(teamId, Map<String, dynamic>.from(cachedTeam))
            : null,
        myRole: info?['myRole'] is String
            ? TeamRole.fromId(info!['myRole'])
            : null,
      ),
    );
  }

  void _onRemoteTeam(String teamId, Map<String, dynamic>? data) {
    if (_teamId != teamId || data == null) return;
    _emit(_snapshot.copyWith(team: teamFromFirestore(teamId, data)));
    unawaited(_writeTeamInfo());
  }

  void _onRemoteMember(String teamId, Map<String, dynamic>? data) {
    if (_teamId != teamId) return;
    // 문서가 없으면(내보내짐·팀 삭제) 역할을 지웁니다. 팀 닫기는 온보딩 게이트가 합니다.
    _emit(
      data == null
          ? _snapshot.copyWith(clearMyRole: true)
          : _snapshot.copyWith(myRole: TeamRole.fromId(data['role'])),
    );
    unawaited(_writeTeamInfo());
  }

  Future<void> _writeTeamInfo() async {
    final teamId = _teamId;
    if (teamId == null) return;
    final team = _snapshot.team;
    try {
      await _cache.writeTeamInfo(teamId, <String, dynamic>{
        if (team != null)
          'team': <String, dynamic>{
            'name': team.name,
            'ownerUid': team.ownerUid,
            'inviteCode': team.inviteCode,
            'logoUrl': team.logoUrl,
            'memberCount': team.memberCount,
          },
        'myRole': _snapshot.myRole?.id,
      });
    } catch (e) {
      debugPrint('팀 정보 캐시 저장 실패: $e');
    }
  }

  /// 원본 항목들의 작성자 맵 ([TeamSnapshot.authors]).
  Map<String, String> _collectAuthors() {
    final authors = <String, String>{};
    for (final key in TeamDataKey.values) {
      for (final MapEntry(key: id, value: item) in _raw[key]!.entries) {
        final author = item['createdBy'];
        if (author is String && author.isNotEmpty) {
          authors[TeamSnapshot.authorKey(key, id)] = author;
        }
      }
    }
    return Map.unmodifiable(authors);
  }

  /// [key] 종류의 항목과 작성자 맵을 원본에 맞춰 바꾼 스냅샷.
  TeamSnapshot _withItems(TeamSnapshot base, TeamDataKey key) {
    return base
        .withItems(key, _parseItems(key))
        .copyWith(authors: _collectAuthors());
  }

  void _onRemoteItems(
    String teamId,
    TeamDataKey key,
    List<Map<String, dynamic>> items,
  ) {
    if (_teamId != teamId) return; // 팀을 바꾼 뒤 늦게 도착한 이벤트 무시
    _replaceRaw(key, items);
    _emit(
      _withItems(
        _snapshot,
        key,
      ).copyWith(isRemoteConnected: true, clearError: true),
    );
    unawaited(_writeCache(key));
  }

  // ---------------------------------------------------------------------------
  // 항목 쓰기
  // ---------------------------------------------------------------------------

  @override
  String newItemId() => _remote?.newDocumentId() ?? _localAutoId();

  @override
  Future<void> upsertItem(TeamDataItem item) => upsertItems([item]);

  @override
  Future<void> upsertItems(List<TeamDataItem> items) async {
    final byKey = <TeamDataKey, List<TeamDataItem>>{};
    for (final item in items) {
      (byKey[item.dataKey] ??= []).add(item);
    }

    for (final entry in byKey.entries) {
      final key = entry.key;
      final map = _raw[key]!;
      final entities = _entities[key]!;
      var maxOrder = _maxSortOrder(map);
      final writes = <TeamItemWrite>[];

      for (final item in entry.value) {
        final data = sanitizeItemsForFirestore([item.toFirestoreJson()]).single;
        final existing = map[item.id];
        entities[item.id] = item;
        if (existing != null) {
          map[item.id] = {...existing, ...data, 'id': item.id};
          writes.add(TeamItemWrite.update(id: item.id, data: data));
        } else {
          maxOrder += 1;
          map[item.id] = {
            ...data,
            'id': item.id,
            'sortOrder': maxOrder,
            'createdBy': ?_uid,
          };
          writes.add(
            TeamItemWrite.create(id: item.id, data: data, sortOrder: maxOrder),
          );
        }
      }

      _emit(_withItems(_snapshot, key));
      await _writeCache(key);
      _sendRemote(
        key,
        (remote, teamId, uid) =>
            remote.writeItems(teamId, key, writes, uid: uid),
        '저장',
      );
    }
  }

  @override
  Future<void> deleteItem(TeamDataKey key, String id) async {
    final removed = _raw[key]!.remove(id);
    _entities[key]!.remove(id);
    if (removed == null) return;
    _emit(_withItems(_snapshot, key));
    await _writeCache(key);
    _sendRemote(
      key,
      (remote, teamId, _) => remote.deleteItem(teamId, key, id),
      '삭제',
    );
  }

  @override
  Future<void> seedDefaultData() {
    final missing = DefaultTeamData.seedItems
        .where((item) => !_raw[item.dataKey]!.containsKey(item.id))
        .toList(growable: false);
    if (missing.isEmpty) return Future.value();
    return upsertItems(missing);
  }

  /// 원격 쓰기를 기다리지 않고 보내며, 실패하면 `lastError`에 남깁니다.
  void _sendRemote(
    TeamDataKey key,
    Future<void> Function(
      TeamRemoteDataSource remote,
      String teamId,
      String uid,
    )
    send,
    String action,
  ) {
    if (!_canWriteRemote) return;
    unawaited(
      send(_remote!, _teamId!, _uid!).catchError((Object e) {
        final message = "'${key.collection}' $action 실패: $e";
        debugPrint(message);
        _emit(_snapshot.copyWith(lastError: message));
      }),
    );
  }

  // ---------------------------------------------------------------------------
  // 내부 헬퍼
  // ---------------------------------------------------------------------------

  void _replaceRaw(TeamDataKey key, List<Map<String, dynamic>> items) {
    final map = _raw[key]!..clear();
    final entities = _entities[key]!..clear();
    for (final item in items) {
      final id = item['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      map[id] = Map<String, dynamic>.from(item);
      entities[id] = _fromJson(key, item);
    }
  }

  /// 로컬 모드의 원본 맵을 현재 스냅샷(기본 데이터)으로 채웁니다.
  void _resetRawFromSnapshot() {
    for (final key in TeamDataKey.values) {
      final map = _raw[key]!..clear();
      final entities = _entities[key]!..clear();
      final items = _snapshot.itemsOf(key);
      for (var i = 0; i < items.length; i++) {
        map[items[i].id] = {...items[i].toFirestoreJson(), 'sortOrder': i};
        entities[items[i].id] = items[i];
      }
    }
  }

  /// `sortOrder` 오름차순(없으면 맨 뒤), 같으면 들어온 순서로 정렬된 원본 항목.
  List<Map<String, dynamic>> _sortedRaw(TeamDataKey key) {
    final entries = _raw[key]!.values.toList(growable: false);
    final indexed = [
      for (var i = 0; i < entries.length; i++) (index: i, item: entries[i]),
    ];
    indexed.sort((a, b) {
      final byOrder = _sortOrderOf(a.item).compareTo(_sortOrderOf(b.item));
      return byOrder != 0 ? byOrder : a.index.compareTo(b.index);
    });
    return [for (final e in indexed) e.item];
  }

  static int _sortOrderOf(Map<String, dynamic> item) {
    final value = item['sortOrder'];
    if (value is int) return value;
    if (value is num) return value.toInt();
    return 1 << 30;
  }

  static int _maxSortOrder(Map<String, Map<String, dynamic>> map) {
    var max = -1;
    for (final item in map.values) {
      final value = item['sortOrder'];
      if (value is num && value.toInt() > max) max = value.toInt();
    }
    return max;
  }

  /// [key] 종류의 엔티티를 정렬 순서대로 나열합니다.
  List<TeamDataItem> _parseItems(TeamDataKey key) {
    final entities = _entities[key]!;
    return [
      for (final raw in _sortedRaw(key))
        entities[raw['id']] ?? _fromJson(key, raw),
    ];
  }

  static TeamDataItem _fromJson(TeamDataKey key, Map<String, dynamic> json) {
    return switch (key) {
      TeamDataKey.roster => RosterPlayer.fromJson(json),
      TeamDataKey.schedule => ScheduleGame.fromJson(json),
      TeamDataKey.skills => SkillItem.fromJson(json),
      TeamDataKey.rules => RuleItem.fromJson(json),
      TeamDataKey.tactics => TacticItem.fromJson(json),
      TeamDataKey.lineups => LineupQuarter.fromJson(json),
    };
  }

  Future<void> _writeCache(TeamDataKey key) async {
    final teamId = _teamId;
    if (teamId == null) return;
    try {
      await _cache.writeItems(teamId, key, _sortedRaw(key));
    } catch (e) {
      debugPrint("'${key.collection}' 캐시 저장 실패: $e");
    }
  }

  static const String _autoIdChars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

  /// 원격이 없을 때 쓰는 Firestore 자동 ID 형식(20자)의 로컬 ID.
  String _localAutoId() {
    return String.fromCharCodes(
      List.generate(
        20,
        (_) => _autoIdChars.codeUnitAt(_random.nextInt(_autoIdChars.length)),
      ),
    );
  }

  Future<void> _cancelSubscriptions() async {
    for (final sub in _subscriptions.values) {
      await sub.cancel();
    }
    _subscriptions.clear();
    for (final sub in _metaSubscriptions) {
      await sub.cancel();
    }
    _metaSubscriptions.clear();
  }

  @override
  Future<void> dispose() async {
    await _cancelSubscriptions();
    await _snapshotController.close();
  }
}
