import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

/// 기록된 원격 쓰기 한 건.
class _RecordedWrite {
  _RecordedWrite(this.teamId, this.key, this.write, this.uid);

  final String teamId;
  final TeamDataKey key;
  final TeamItemWrite write;
  final String uid;
}

class _FakeTeamRemote implements TeamRemoteDataSource {
  _FakeTeamRemote({this.failWrites = false});

  final bool failWrites;
  final List<_RecordedWrite> writes = [];
  final List<(String teamId, TeamDataKey key, String id)> deletes = [];
  final Map<String, StreamController<List<Map<String, dynamic>>>> _controllers =
      {};
  int _idSeq = 0;

  StreamController<List<Map<String, dynamic>>> _controller(
    String teamId,
    TeamDataKey key,
  ) {
    return _controllers.putIfAbsent(
      '$teamId/${key.collection}',
      StreamController<List<Map<String, dynamic>>>.broadcast,
    );
  }

  /// [teamId] 팀 [key] 컬렉션의 실시간 이벤트를 흉내 냅니다.
  void push(String teamId, TeamDataKey key, List<Map<String, dynamic>> items) {
    _controller(teamId, key).add(items);
  }

  @override
  String newDocumentId() => 'auto${_idSeq++}';

  @override
  Stream<List<Map<String, dynamic>>> watchItems(
    String teamId,
    TeamDataKey key,
  ) => _controller(teamId, key).stream;

  @override
  Future<void> writeItems(
    String teamId,
    TeamDataKey key,
    List<TeamItemWrite> writes, {
    required String uid,
  }) async {
    if (failWrites) throw StateError('permission-denied');
    for (final write in writes) {
      this.writes.add(_RecordedWrite(teamId, key, write, uid));
    }
  }

  @override
  Future<void> deleteItem(String teamId, TeamDataKey key, String id) async {
    if (failWrites) throw StateError('permission-denied');
    deletes.add((teamId, key, id));
  }

  final Map<String, StreamController<Map<String, dynamic>?>> _docControllers =
      {};

  StreamController<Map<String, dynamic>?> _docController(String path) {
    return _docControllers.putIfAbsent(
      path,
      StreamController<Map<String, dynamic>?>.broadcast,
    );
  }

  /// 팀 문서 실시간 이벤트를 흉내 냅니다.
  void pushTeam(String teamId, Map<String, dynamic>? data) =>
      _docController('teams/$teamId').add(data);

  /// 멤버 문서 실시간 이벤트를 흉내 냅니다.
  void pushMember(String teamId, String uid, Map<String, dynamic>? data) =>
      _docController('teams/$teamId/members/$uid').add(data);

  @override
  Stream<Map<String, dynamic>?> watchTeam(String teamId) =>
      _docController('teams/$teamId').stream;

  @override
  Stream<Map<String, dynamic>?> watchMember(String teamId, String uid) =>
      _docController('teams/$teamId/members/$uid').stream;

  Future<void> close() async {
    for (final c in _controllers.values) {
      await c.close();
    }
    for (final c in _docControllers.values) {
      await c.close();
    }
  }
}

/// 비동기 원격 쓰기(기다리지 않음)와 스트림 이벤트가 처리되도록 한 틱 넘깁니다.
Future<void> _flush() => Future<void>.delayed(Duration.zero);

const _player = RosterPlayer(
  id: 'r1',
  name: '김철수',
  number: '7',
  position: 'PG',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Firestore schema compatibility & sanitization', () {
    test('sanitizeItemsForFirestore strips dataUrl, previewUrl, bytes, and url-less entries', () {
      final raw = [
        {
          'id': 't1',
          'title': '픽앤롤',
          'media': [
            {
              'type': 'image',
              'url': 'https://firebasestorage.googleapis.com/icf/a.jpg',
              'name': 'a.jpg',
              'dataUrl': 'data:image/jpeg;base64,AAAA',
              'previewUrl': 'blob:https://example.com/123',
            },
            {
              'type': 'image',
              'url': '',
              'name': 'local-only.jpg',
              'dataUrl': 'data:image/jpeg;base64,BBBB',
            },
            {'type': 'image', 'name': 'pending-bytes.jpg'},
          ],
        },
      ];

      final sanitized = sanitizeItemsForFirestore(raw);
      final media = sanitized.first['media'] as List;

      expect(media.length, 1);
      expect(media.first, {
        'type': 'image',
        'url': 'https://firebasestorage.googleapis.com/icf/a.jpg',
        'name': 'a.jpg',
      });
    });

    test('domain entities support legacy fields, null safety, and exact Firestore JSON', () {
      final tactic = TacticItem.fromJson({
        'id': 't_1',
        'title': '2-3 존 브레이크',
        'desc': '하이포스트 플래시',
        'link': 'https://youtu.be/legacy',
        'courtView': 'full',
        'tokens': [
          {
            'id': 'token-off-pg',
            'label': '1',
            'role': 'PG',
            'type': 'offense',
            'x': 30,
            'y': 40.5,
          },
        ],
        'routes': [
          {
            'points': [
              {'x': 30, 'y': 40},
              {'x': 45, 'y': 55},
            ],
            'color': '#FF6B00',
            'tool': 'arrow',
          },
        ],
        'media': [
          {
            'type': 'image',
            'url': 'https://example.com/play.jpg',
            'name': 'play.jpg',
            'dataUrl': 'data:image/png;base64,xxx',
          },
          {'type': 'image', 'name': 'unsaved.jpg'},
        ],
      });

      expect(tactic.links, ['https://youtu.be/legacy']);
      expect(tactic.courtView, 'full');
      expect(tactic.tokens.single.y, 40.5);
      expect(tactic.routes.single.points.length, 2);

      final out = tactic.toFirestoreJson();
      expect(out['media'], [
        {
          'type': 'image',
          'url': 'https://example.com/play.jpg',
          'name': 'play.jpg',
        },
      ]);

      final game = ScheduleGame.fromJson({
        'id': 's_1',
        'opponent': '인창 올스타',
        'date': '2026-12-20',
        'time': '19:00~21:00',
        'location': '구리체육관',
        'participants': '김철수, 이영희',
        'finished': true,
        'ourScore': '64',
        'oppScore': 58,
      });
      expect(game.ourScore, 64);
      expect(game.oppScore, 58);
      expect(game.toFirestoreJson()['finished'], isTrue);

      final skill = SkillItem.fromJson({
        'id': 'k_1',
        'name': '유로스텝',
        'link': 'https://youtu.be/euro',
      });
      expect(skill.category, '기타');
      expect(skill.links, ['https://youtu.be/euro']);
    });
  });

  group('FirebaseMediaStorageRepository & image compression', () {
    test(
      'buildStorageImagePath uses teams/<teamId>/image/<ts>_<rand>.<ext>',
      () {
        final path = buildStorageImagePath(
          'photo.PNG',
          teamId: 'team-a',
          now: DateTime.fromMillisecondsSinceEpoch(1700000000000),
          randomSuffix: 42,
        );
        expect(path, 'teams/team-a/image/1700000000000_42.png');

        final fallback = buildStorageImagePath(
          'noext',
          teamId: 'team-a',
          now: DateTime.fromMillisecondsSinceEpoch(1700000000000),
          randomSuffix: 7,
        );
        expect(fallback, 'teams/team-a/image/1700000000000_7.jpg');
      },
    );

    test('compressImageBytes resizes images larger than 1920px preserving aspect ratio', () {
      final large = img.Image(width: 2400, height: 1200);
      final encoded = Uint8List.fromList(img.encodePng(large));

      final compressed = compressImageBytes(encoded);
      final decoded = img.decodeImage(compressed);

      expect(decoded, isNotNull);
      expect(decoded!.width, 1920);
      expect(decoded.height, 960);

      final invalid = Uint8List.fromList([1, 2, 3, 4]);
      expect(compressImageBytes(invalid), invalid);
    });

    test('uploadMediaItems uploads pending bytes to the current team path and preserves existing URLs', () async {
      final uploadedPaths = <String>[];
      final repo = FirebaseMediaStorageRepository(
        teamIdProvider: () => 'team-a',
        uploader: (path, bytes, contentType) async {
          uploadedPaths.add(path);
          expect(contentType, 'image/jpeg');
          expect(bytes.isNotEmpty, isTrue);
          return 'https://firebasestorage.googleapis.com/$path';
        },
      );

      final samplePng = Uint8List.fromList(
        img.encodePng(img.Image(width: 100, height: 80)),
      );

      final result = await repo.uploadMediaItems([
        const MediaItem(
          type: 'image',
          url: 'https://example.com/existing.jpg',
          name: 'existing.jpg',
        ),
        MediaItem(type: 'image', name: 'new_photo.png', bytes: samplePng),
      ]);

      expect(uploadedPaths.length, 1);
      expect(uploadedPaths.single.startsWith('teams/team-a/image/'), isTrue);
      expect(result.length, 2);
      expect(result[0].url, 'https://example.com/existing.jpg');
      expect(result[1].hasRemoteUrl, isTrue);
      expect(result[1].bytes, isNull);
    });

    test(
      'uploadMediaItems refuses pending uploads when no team is open',
      () async {
        final repo = FirebaseMediaStorageRepository(
          teamIdProvider: () => null,
          uploader: (path, bytes, contentType) async => fail('업로드되면 안 됩니다'),
        );
        final samplePng = Uint8List.fromList(
          img.encodePng(img.Image(width: 10, height: 10)),
        );

        // 업로드할 것이 없으면 팀이 없어도 통과합니다.
        final kept = await repo.uploadMediaItems(const [
          MediaItem(
            type: 'image',
            url: 'https://example.com/a.jpg',
            name: 'a.jpg',
          ),
        ]);
        expect(kept.single.url, 'https://example.com/a.jpg');

        await expectLater(
          repo.uploadMediaItems([
            MediaItem(type: 'image', name: 'new.png', bytes: samplePng),
          ]),
          throwsStateError,
        );
      },
    );
  });

  group('normalizeRemoteItem', () {
    test('uses the document id and drops Timestamp metadata for caching', () {
      final item = normalizeRemoteItem('doc-1', {
        'id': 'stale',
        'title': '규칙',
        'sortOrder': 3,
        'createdBy': 'uid-a',
        'createdAt': Timestamp.fromMillisecondsSinceEpoch(1),
        'updatedAt': Timestamp.fromMillisecondsSinceEpoch(2),
      });
      expect(item, {
        'id': 'doc-1',
        'title': '규칙',
        'sortOrder': 3,
        'createdBy': 'uid-a',
      });
    });
  });

  group('TeamDataRepositoryImpl (teams/{teamId}, item-level writes)', () {
    late SharedPreferences prefs;
    late LocalCacheDataSource cache;
    late _FakeTeamRemote remote;
    late TeamDataRepositoryImpl repository;

    setUp(() async {
      prefs = await SharedPreferences.getInstance();
      cache = LocalCacheDataSource(prefs: prefs);
      remote = _FakeTeamRemote();
      repository = TeamDataRepositoryImpl(
        cacheDataSource: cache,
        remoteDataSource: remote,
      );
      addTearDown(() async {
        await repository.dispose();
        await remote.close();
      });
    });

    test(
      'restores the last team cache first, then syncs that team in real time',
      () async {
        await cache.writeLastTeamId('team-a');
        await cache.writeItems('team-a', TeamDataKey.roster, [
          {'id': 'r_cached', 'name': '캐시선수', 'number': '7', 'sortOrder': 0},
        ]);

        expect(await repository.restoreLastTeam(), 'team-a');
        expect(repository.currentTeamId, 'team-a');
        expect(repository.currentSnapshot.teamId, 'team-a');
        expect(repository.currentSnapshot.roster.single.name, '캐시선수');
        // 팀을 열면 기본 데이터 대신 그 팀의 데이터만 보여 줍니다.
        expect(repository.currentSnapshot.rules, isEmpty);
        expect(repository.currentSnapshot.isRemoteConnected, isFalse);

        await repository.openTeam(teamId: 'team-a', uid: 'uid-1');
        remote.push('team-a', TeamDataKey.roster, [
          {'id': 'r_live', 'name': '실시간선수', 'number': '23', 'sortOrder': 0},
        ]);
        await _flush();

        expect(repository.currentSnapshot.isRemoteConnected, isTrue);
        expect(repository.currentSnapshot.roster.single.name, '실시간선수');
        final cached = await cache.readItems('team-a', TeamDataKey.roster);
        expect(cached?.single['name'], '실시간선수');
      },
    );

    test('orders items by sortOrder regardless of arrival order', () async {
      await repository.openTeam(teamId: 'team-a', uid: 'uid-1');
      remote.push('team-a', TeamDataKey.rules, [
        {'id': 'u3', 'title': 'C', 'desc': '', 'sortOrder': 2},
        {'id': 'u1', 'title': 'A', 'desc': '', 'sortOrder': 0},
        {'id': 'u2', 'title': 'B', 'desc': '', 'sortOrder': 1},
      ]);
      await _flush();
      expect(repository.currentSnapshot.rules.map((r) => r.title), [
        'A',
        'B',
        'C',
      ]);
    });

    test(
      'creates new items with the next sortOrder and the author uid',
      () async {
        await repository.openTeam(teamId: 'team-a', uid: 'uid-1');
        remote.push('team-a', TeamDataKey.roster, [
          {'id': 'r0', 'name': '기존', 'number': '1', 'sortOrder': 4},
        ]);
        await _flush();

        await repository.upsertItem(_player);
        await _flush();

        expect(repository.currentSnapshot.roster.map((p) => p.id), [
          'r0',
          'r1',
        ]);
        final recorded = remote.writes.single;
        expect(recorded.teamId, 'team-a');
        expect(recorded.key, TeamDataKey.roster);
        expect(recorded.uid, 'uid-1');
        expect(recorded.write.isNew, isTrue);
        expect(recorded.write.sortOrder, 5);
        expect(recorded.write.data['name'], '김철수');
      },
    );

    test('updates only the edited item and keeps its sortOrder', () async {
      await repository.openTeam(teamId: 'team-a', uid: 'uid-2');
      remote.push('team-a', TeamDataKey.roster, [
        {
          'id': 'r1',
          'name': '김철수',
          'number': '7',
          'sortOrder': 0,
          'createdBy': 'uid-1',
        },
        {
          'id': 'r2',
          'name': '이영희',
          'number': '9',
          'sortOrder': 1,
          'createdBy': 'uid-1',
        },
      ]);
      await _flush();

      await repository.upsertItem(_player.copyWith(number: '11'));
      await _flush();

      // 다른 멤버의 항목(r2)은 쓰지 않습니다.
      final recorded = remote.writes.single;
      expect(recorded.write.id, 'r1');
      expect(recorded.write.isNew, isFalse);
      expect(recorded.write.sortOrder, isNull);
      expect(recorded.uid, 'uid-2');
      expect(repository.currentSnapshot.roster.map((p) => p.number), [
        '11',
        '9',
      ]);

      final cached = await cache.readItems('team-a', TeamDataKey.roster);
      expect(cached?.first['sortOrder'], 0);
      expect(cached?.first['createdBy'], 'uid-1');
    });

    test(
      'upsertItems writes several items of the same kind in one call',
      () async {
        await repository.openTeam(teamId: 'team-a', uid: 'uid-1');
        await repository.upsertItems(const [
          ScheduleGame(id: 's1', opponent: 'A', date: '2026-12-01'),
          ScheduleGame(id: 's2', opponent: 'B', date: '2026-12-02'),
        ]);
        await _flush();

        expect(remote.writes.map((w) => w.write.id), ['s1', 's2']);
        expect(remote.writes.map((w) => w.write.sortOrder), [0, 1]);
      },
    );

    test('deletes a single item locally and remotely', () async {
      await repository.openTeam(teamId: 'team-a', uid: 'uid-1');
      await repository.upsertItem(_player);
      await repository.deleteItem(TeamDataKey.roster, 'r1');
      await _flush();

      expect(repository.currentSnapshot.roster, isEmpty);
      expect(remote.deletes.single, ('team-a', TeamDataKey.roster, 'r1'));
      expect(await cache.readItems('team-a', TeamDataKey.roster), isEmpty);
    });

    test(
      'reports remote write failures through lastError without throwing',
      () async {
        final failing = _FakeTeamRemote(failWrites: true);
        final repo = TeamDataRepositoryImpl(
          cacheDataSource: cache,
          remoteDataSource: failing,
        );
        addTearDown(() async {
          await repo.dispose();
          await failing.close();
        });

        await repo.openTeam(teamId: 'team-a', uid: 'uid-1');
        await repo.upsertItem(_player);
        await _flush();

        expect(repo.currentSnapshot.lastError, contains('저장 실패'));
        // 낙관적 갱신은 유지되고, 실제 되돌림은 원격 실시간 스트림이 담당합니다.
        expect(repo.currentSnapshot.roster.single.id, 'r1');
      },
    );

    test(
      'seedDefaultData writes fixed-id defaults once and is idempotent',
      () async {
        await repository.openTeam(teamId: 'team-new', uid: 'owner');
        await repository.seedDefaultData();
        await _flush();

        final seededIds = remote.writes.map((w) => w.write.id).toSet();
        expect(seededIds, containsAll(<String>['k1', 'u1', 'q1']));
        expect(remote.writes.every((w) => w.write.isNew), isTrue);
        expect(
          repository.currentSnapshot.skills.length,
          DefaultTeamData.skills.length,
        );

        final before = remote.writes.length;
        await repository.seedDefaultData();
        await _flush();
        expect(remote.writes.length, before);
      },
    );

    test('switching teams isolates caches and ignores late events from the old team', () async {
      await repository.openTeam(teamId: 'team-a', uid: 'uid-1');
      await repository.upsertItem(_player);

      await repository.openTeam(teamId: 'team-b', uid: 'uid-1');
      expect(repository.currentSnapshot.roster, isEmpty);

      remote.push('team-a', TeamDataKey.roster, [
        {'id': 'late', 'name': '늦은 이벤트', 'number': '0', 'sortOrder': 0},
      ]);
      await _flush();
      expect(repository.currentSnapshot.roster, isEmpty);

      expect(
        (await cache.readItems('team-a', TeamDataKey.roster))?.single['id'],
        'r1',
      );
      expect(await cache.readItems('team-b', TeamDataKey.roster), isNull);
      expect(await cache.readLastTeamId(), 'team-b');
    });

    test(
      'a close requested right after open wins (calls run in order)',
      () async {
        await cache.writeItems('team-a', TeamDataKey.roster, [
          {'id': 'r_cached', 'name': '캐시선수', 'number': '7', 'sortOrder': 0},
        ]);

        // 기다리지 않고 연달아 호출 (로그인 직후 로그아웃)
        final opening = repository.openTeam(teamId: 'team-a', uid: 'uid-1');
        final closing = repository.closeTeam(clearCache: true);
        await Future.wait([opening, closing]);

        expect(repository.currentTeamId, isNull);
        expect(repository.currentSnapshot.roster, isEmpty);
        expect(await cache.readItems('team-a', TeamDataKey.roster), isNull);

        remote.push('team-a', TeamDataKey.roster, [
          {'id': 'late', 'name': '늦은 이벤트', 'number': '0', 'sortOrder': 0},
        ]);
        await _flush();
        expect(repository.currentSnapshot.roster, isEmpty);
      },
    );

    test(
      'closeTeam(clearCache) wipes that team cache and returns to local mode',
      () async {
        await repository.openTeam(teamId: 'team-a', uid: 'uid-1');
        await repository.upsertItem(_player);

        await repository.closeTeam(clearCache: true);

        expect(repository.currentTeamId, isNull);
        expect(repository.currentSnapshot.teamId, isNull);
        expect(repository.currentSnapshot.roster, isEmpty);
        expect(
          repository.currentSnapshot.rules.length,
          DefaultTeamData.rules.length,
        );
        expect(prefs.getKeys().where((k) => k.startsWith('tb_')), isEmpty);
      },
    );

    test('local mode keeps changes in memory only and never touches legacy hoop_ keys', () async {
      SharedPreferences.setMockInitialValues({
        'hoop_roster': '[{"id":"legacy","name":"레거시"}]',
      });
      final localPrefs = await SharedPreferences.getInstance();
      final local = TeamDataRepositoryImpl(
        cacheDataSource: LocalCacheDataSource(prefs: localPrefs),
      );
      addTearDown(local.dispose);

      expect(await local.restoreLastTeam(), isNull);
      expect(local.currentSnapshot.roster, isEmpty);

      final id = local.newItemId();
      expect(id.length, 20);
      await local.upsertItem(_player.copyWith(id: id));

      expect(local.currentSnapshot.roster.single.id, id);
      expect(localPrefs.getKeys(), {'hoop_roster'});
    });
  });
}
