import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRemoteDataSource implements IcfRemoteDataSource {
  _FakeRemoteDataSource({this.shouldThrowOnGet = false});

  final bool shouldThrowOnGet;
  final Map<IcfDataKey, List<Map<String, dynamic>>> docs = {};
  final Map<IcfDataKey, StreamController<List<Map<String, dynamic>>?>>
  controllers = {
    for (final key in IcfDataKey.values)
      key: StreamController<List<Map<String, dynamic>>?>.broadcast(),
  };

  void pushSnapshot(IcfDataKey key, List<Map<String, dynamic>> items) {
    docs[key] = items;
    controllers[key]!.add(items);
  }

  @override
  Future<List<Map<String, dynamic>>?> getDocumentItems(IcfDataKey key) async {
    if (shouldThrowOnGet) {
      throw StateError('Simulated offline failure');
    }
    return docs[key];
  }

  @override
  Future<void> setDocumentItems(
    IcfDataKey key,
    List<Map<String, dynamic>> items,
  ) async {
    docs[key] = sanitizeItemsForFirestore(items);
  }

  @override
  Stream<List<Map<String, dynamic>>?> watchDocumentItems(IcfDataKey key) {
    return controllers[key]!.stream;
  }

  Future<void> close() async {
    for (final c in controllers.values) {
      await c.close();
    }
  }
}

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
      'buildStorageImagePath matches legacy image/<ts>_<rand>.<ext> rule',
      () {
        final path = buildStorageImagePath(
          'photo.PNG',
          now: DateTime.fromMillisecondsSinceEpoch(1700000000000),
          randomSuffix: 42,
        );
        expect(path, 'image/1700000000000_42.png');

        final fallback = buildStorageImagePath(
          'noext',
          now: DateTime.fromMillisecondsSinceEpoch(1700000000000),
          randomSuffix: 7,
        );
        expect(fallback, 'image/1700000000000_7.jpg');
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

    test(
      'uploadMediaItems uploads pending bytes and preserves existing URLs',
      () async {
        final uploadedPaths = <String>[];
        final repo = FirebaseMediaStorageRepository(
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
        expect(uploadedPaths.single.startsWith('image/'), isTrue);
        expect(result.length, 2);
        expect(result[0].url, 'https://example.com/existing.jpg');
        expect(result[1].hasRemoteUrl, isTrue);
        expect(result[1].bytes, isNull);
      },
    );
  });

  group('IcfRepositoryImpl offline-first & real-time sync', () {
    test('loads local cache first, seeds missing remote docs, and reacts to snapshots', () async {
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheDataSource(prefs: prefs);
      await cache.writeItems(IcfDataKey.roster, [
        {'id': 'r_cached', 'name': '캐시선수', 'number': '7', 'position': 'PG'},
      ]);

      final remote = _FakeRemoteDataSource();
      addTearDown(remote.close);
      remote.docs[IcfDataKey.roster] = [
        {'id': 'r_live', 'name': '실시간선수', 'number': '23', 'position': 'SF'},
      ];

      final repository = IcfRepositoryImpl(
        cacheDataSource: cache,
        remoteDataSource: remote,
      );
      addTearDown(repository.dispose);

      await repository.loadCache();
      expect(repository.currentSnapshot.roster.single.name, '캐시선수');

      await repository.initialize();
      expect(repository.currentSnapshot.isRemoteConnected, isTrue);
      expect(repository.currentSnapshot.roster.single.name, '실시간선수');
      expect(
        repository.currentSnapshot.skills.length,
        DefaultIcfData.skills.length,
      );
      expect(
        remote.docs[IcfDataKey.rules]?.length,
        DefaultIcfData.rules.length,
      );

      remote.pushSnapshot(IcfDataKey.schedule, [
        {
          'id': 's_99',
          'opponent': '상대팀',
          'date': '2026-12-25',
          'time': '14:00~16:00',
          'location': '체육관',
          'participants': '',
          'finished': false,
        },
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(repository.currentSnapshot.schedule.single.opponent, '상대팀');
      final cachedSchedule = await cache.readItems(IcfDataKey.schedule);
      expect(cachedSchedule?.single['opponent'], '상대팀');
    });

    test(
      'falls back cleanly to local cache when offline or remote fails',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final cache = LocalCacheDataSource(prefs: prefs);
        await cache.writeItems(IcfDataKey.rules, [
          {'id': 'u_local', 'title': '로컬 룰', 'desc': '오프라인 캐시 테스트'},
        ]);

        final failingRemote = _FakeRemoteDataSource(shouldThrowOnGet: true);
        addTearDown(failingRemote.close);

        final repository = IcfRepositoryImpl(
          cacheDataSource: cache,
          remoteDataSource: failingRemote,
        );
        addTearDown(repository.dispose);

        await repository.initialize();
        expect(repository.currentSnapshot.isInitialized, isTrue);
        expect(repository.currentSnapshot.isRemoteConnected, isFalse);
        expect(repository.currentSnapshot.rules.single.title, '로컬 룰');
      },
    );
  });
}
