import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/core/theme/theme_controller.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/rules/rules.dart';
import 'package:team_basket/features/team/team.dart';
import 'package:team_basket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_repository.dart';
import 'support/live_team_repository.dart';

const _owner = AuthUser(
  uid: 'google:owner',
  displayName: '팀장님',
  provider: SocialProvider.google,
);

TeamMember _member(String uid, TeamRole role, {DateTime? joinedAt}) =>
    TeamMember(
      uid: uid,
      teamId: 't1',
      role: role,
      displayName: uid,
      joinedAt: joinedAt,
    );

/// 팀 t1('강변', 팀장 [_owner], 초대 코드 OLDC2345)을 만듭니다.
Future<void> _seedTeam(FakeFirebaseFirestore db, {int memberCount = 1}) async {
  await db.doc('teams/t1').set({
    'name': '강변',
    'ownerUid': _owner.uid,
    'inviteCode': 'OLDC2345',
    'logoUrl': null,
    'memberCount': memberCount,
  });
  await db.doc('inviteCodes/OLDC2345').set({'teamId': 't1', 'teamName': '강변'});
  await _addMember(db, _owner.uid, 'owner', DateTime(2026, 12, 1));
}

Future<void> _addMember(
  FakeFirebaseFirestore db,
  String uid,
  String role, [
  DateTime? joinedAt,
]) {
  return db.doc('teams/t1/members/$uid').set({
    'uid': uid,
    'teamId': 't1',
    'role': role,
    'displayName': uid == _owner.uid ? _owner.displayName : uid,
    'joinedAt': Timestamp.fromDate(joinedAt ?? DateTime(2026, 12, 2)),
  });
}

Future<void> _addRequest(
  FakeFirebaseFirestore db,
  String uid, {
  String status = 'pending',
}) {
  return db.doc('teams/t1/joinRequests/$uid').set({
    'uid': uid,
    'teamId': 't1',
    'teamName': '강변',
    'displayName': '신입 $uid',
    'status': status,
    'requestedAt': Timestamp.fromDate(DateTime(2026, 12, 3)),
  });
}

JoinRequest _request(String uid) => JoinRequest(
  uid: uid,
  teamId: 't1',
  teamName: '강변',
  status: JoinRequestStatus.pending,
  displayName: '신입 $uid',
);

/// 조건이 맞을 때까지 이벤트 루프를 돌립니다.
Future<void> _until(bool Function() condition) async {
  for (var i = 0; i < 200; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('condition not met in time');
}

/// 가짜 Firestore에 연결한 팀 데이터 Repository를 [uid]로 t1 팀에 엽니다.
Future<TeamDataRepositoryImpl> _openTeamData(
  FakeFirebaseFirestore db,
  String uid,
) async {
  final repo = TeamDataRepositoryImpl(
    remoteDataSource: FirestoreTeamDataSource(firestore: db),
  );
  await repo.openTeam(teamId: 't1', uid: uid);
  return repo;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Team permissions', () {
    test('role matrix for team management (design doc 6)', () {
      final owner = _member('o', TeamRole.owner);
      final manager = _member('m', TeamRole.manager);
      final member = _member('u', TeamRole.member);

      expect(TeamPermissions.canManageRequests(TeamRole.owner), isTrue);
      expect(TeamPermissions.canManageRequests(TeamRole.manager), isTrue);
      expect(TeamPermissions.canManageRequests(TeamRole.member), isFalse);
      expect(TeamPermissions.canManageInviteCode(null), isFalse);

      // 팀장은 운영진·팀원을, 운영진은 팀원만 내보낼 수 있고, 자신·팀장은 내보낼 수 없습니다.
      bool remove(TeamRole actor, String actorUid, TeamMember target) =>
          TeamPermissions.canRemoveMember(
            actor: actor,
            actorUid: actorUid,
            target: target,
          );
      expect(remove(TeamRole.owner, 'o', manager), isTrue);
      expect(remove(TeamRole.owner, 'o', member), isTrue);
      expect(remove(TeamRole.owner, 'o', owner), isFalse);
      expect(remove(TeamRole.manager, 'm', member), isTrue);
      expect(remove(TeamRole.manager, 'm', manager), isFalse);
      expect(
        remove(TeamRole.member, 'u', _member('x', TeamRole.member)),
        isFalse,
      );

      expect(
        TeamPermissions.canTransferOwnership(
          actor: TeamRole.owner,
          actorUid: 'o',
          target: member,
        ),
        isTrue,
      );
      expect(
        TeamPermissions.canTransferOwnership(
          actor: TeamRole.manager,
          actorUid: 'm',
          target: member,
        ),
        isFalse,
      );
      expect(TeamPermissions.canLeave(TeamRole.owner), isFalse);
      expect(TeamPermissions.canLeave(TeamRole.member), isTrue);
      expect(TeamPermissions.canDeleteTeam(TeamRole.owner), isTrue);
      expect(TeamPermissions.canDeleteTeam(TeamRole.manager), isFalse);
    });

    test('members are listed owner → manager → member, then by join date', () {
      final sorted = sortTeamMembers([
        _member('late', TeamRole.member, joinedAt: DateTime(2026, 12, 9)),
        _member('pending', TeamRole.member),
        _member('early', TeamRole.member, joinedAt: DateTime(2026, 12, 2)),
        _member('boss', TeamRole.owner, joinedAt: DateTime(2026, 12, 5)),
        _member('staff', TeamRole.manager, joinedAt: DateTime(2026, 12, 6)),
      ]);
      expect(sorted.map((m) => m.uid), [
        'boss',
        'staff',
        'early',
        'late',
        'pending',
      ]);
    });

    test('snapshot allows deleting own items, or any item for staff', () {
      const rule = RuleItem(id: 'r1', title: '규칙');
      final authors = {TeamSnapshot.authorKey(TeamDataKey.rules, 'r1'): 'a'};

      expect(const TeamSnapshot().canDelete(rule), isTrue, reason: '로컬 모드');
      expect(
        TeamSnapshot.forTeam('t1')
            .copyWith(myUid: 'a', myRole: TeamRole.member, authors: authors)
            .canDelete(rule),
        isTrue,
      );
      expect(
        TeamSnapshot.forTeam('t1')
            .copyWith(myUid: 'b', myRole: TeamRole.member, authors: authors)
            .canDelete(rule),
        isFalse,
      );
      expect(
        TeamSnapshot.forTeam('t1')
            .copyWith(myUid: 'b', myRole: TeamRole.owner, authors: authors)
            .canDelete(rule),
        isTrue,
      );
      expect(
        TeamSnapshot.forTeam('t1')
            .copyWith(myUid: 'b', myRole: TeamRole.member)
            .canDelete(rule),
        isFalse,
        reason: '작성자를 모르면 팀장·운영진만',
      );
    });
  });

  group('FirestoreTeamRepository team management', () {
    late FakeFirebaseFirestore db;
    late FirestoreTeamRepository repo;
    late List<String> deleteCalls;

    setUp(() async {
      db = FakeFirebaseFirestore();
      deleteCalls = [];
      repo = FirestoreTeamRepository(
        firestore: db,
        inviteCodeGenerator: () => 'NEWC2345',
        deleteTeamCall: (teamId) async => deleteCalls.add(teamId),
      );
      await _seedTeam(db);
    });

    test('accepting a request removes it, adds a member, and counts', () async {
      await _addRequest(db, 'u2');

      await repo.acceptJoinRequest(request: _request('u2'));

      expect((await db.doc('teams/t1/joinRequests/u2').get()).exists, isFalse);
      final member = (await db.doc('teams/t1/members/u2').get()).data()!;
      expect(member['role'], 'member');
      expect(member['uid'], 'u2');
      expect(member['teamId'], 't1');
      expect(member['displayName'], '신입 u2');
      expect((await db.doc('teams/t1').get()).data()!['memberCount'], 2);
    });

    test('accepting a cancelled or rejected request fails clearly', () async {
      await expectLater(
        repo.acceptJoinRequest(request: _request('gone')),
        throwsA(isA<TeamException>()),
      );
      await _addRequest(db, 'u3', status: 'rejected');
      await expectLater(
        repo.acceptJoinRequest(request: _request('u3')),
        throwsA(isA<TeamException>()),
      );
      expect((await db.doc('teams/t1/members/u3').get()).exists, isFalse);
    });

    test('rejecting keeps the request as rejected with the decider', () async {
      await _addRequest(db, 'u2');
      await repo.rejectJoinRequest(
        request: _request('u2'),
        decidedBy: _owner.uid,
      );
      final data = (await db.doc('teams/t1/joinRequests/u2').get()).data()!;
      expect(data['status'], 'rejected');
      expect(data['decidedBy'], _owner.uid);
    });

    test('pending request stream skips rejected requests', () async {
      await _addRequest(db, 'u2');
      await _addRequest(db, 'u3', status: 'rejected');
      final pending = await repo.watchPendingJoinRequests('t1').first;
      expect(pending.map((r) => r.uid), ['u2']);
    });

    test('member stream is sorted with the owner first', () async {
      await _addMember(db, 'u2', 'member', DateTime(2026, 11, 1));
      final members = await repo.watchMembers('t1').first;
      expect(members.map((m) => m.uid), [_owner.uid, 'u2']);
    });

    test('regenerating the invite code replaces the old one', () async {
      final code = await repo.regenerateInviteCode('t1');

      expect(code, 'NEWC2345');
      expect((await db.doc('inviteCodes/OLDC2345').get()).exists, isFalse);
      final invite = (await db.doc('inviteCodes/NEWC2345').get()).data()!;
      expect(invite['teamId'], 't1');
      expect(invite['teamName'], '강변');
      expect((await db.doc('teams/t1').get()).data()!['inviteCode'], code);
    });

    test('renaming the team also renames the invite code copy', () async {
      await repo.renameTeam(teamId: 't1', name: '  새 이름 ');
      expect((await db.doc('teams/t1').get()).data()!['name'], '새 이름');
      expect((await db.doc('teams/t1').get()).data()!['nameKey'], '새이름');
      expect(
        (await db.doc('inviteCodes/OLDC2345').get()).data()!['teamName'],
        '새 이름',
      );
    });

    test('removing a member decrements the count; the owner stays', () async {
      await db.doc('teams/t1').update({'memberCount': 2});
      await _addMember(db, 'u2', 'member');

      await repo.removeMember(teamId: 't1', uid: 'u2');
      expect((await db.doc('teams/t1/members/u2').get()).exists, isFalse);
      expect((await db.doc('teams/t1').get()).data()!['memberCount'], 1);

      await expectLater(
        repo.removeMember(teamId: 't1', uid: _owner.uid),
        throwsA(isA<TeamException>()),
      );
      expect(
        (await db.doc('teams/t1/members/${_owner.uid}').get()).exists,
        isTrue,
      );
    });

    test('transferring ownership swaps roles and the team owner', () async {
      await _addMember(db, 'u2', 'member');

      await repo.transferOwnership(
        teamId: 't1',
        fromUid: _owner.uid,
        toUid: 'u2',
      );

      expect(
        (await db.doc('teams/t1/members/${_owner.uid}').get()).data()!['role'],
        'member',
      );
      expect(
        (await db.doc('teams/t1/members/u2').get()).data()!['role'],
        'owner',
      );
      expect((await db.doc('teams/t1').get()).data()!['ownerUid'], 'u2');

      // 이제 팀장이 아니므로 다시 넘길 수 없습니다.
      await expectLater(
        repo.transferOwnership(teamId: 't1', fromUid: _owner.uid, toUid: 'u2'),
        throwsA(isA<TeamException>()),
      );
    });

    test('team deletion goes through the Cloud Function', () async {
      await repo.deleteTeam('t1');
      expect(deleteCalls, ['t1']);

      final denied = FirestoreTeamRepository(
        firestore: db,
        deleteTeamCall: (_) => Future.error(
          FirebaseFunctionsException(
            code: 'permission-denied',
            message: 'denied',
          ),
        ),
      );
      await expectLater(
        denied.deleteTeam('t1'),
        throwsA(
          isA<TeamException>().having(
            (e) => e.message,
            'message',
            contains('팀장만'),
          ),
        ),
      );
    });
  });

  group('TeamDataRepositoryImpl team info', () {
    test('opening a team loads the team, my role, and item authors', () async {
      final db = FakeFirebaseFirestore();
      await _seedTeam(db);
      await db.doc('teams/t1/rules/r1').set({
        'id': 'r1',
        'title': '규칙',
        'desc': '',
        'sortOrder': 0,
        'createdBy': 'someone',
      });

      final repo = await _openTeamData(db, _owner.uid);
      addTearDown(repo.dispose);
      await _until(
        () =>
            repo.currentSnapshot.team != null &&
            repo.currentSnapshot.myRole != null &&
            repo.currentSnapshot.rules.isNotEmpty,
      );

      final snap = repo.currentSnapshot;
      expect(snap.team!.name, '강변');
      expect(snap.team!.inviteCode, 'OLDC2345');
      expect(snap.myUid, _owner.uid);
      expect(snap.myRole, TeamRole.owner);
      expect(snap.authorOf(snap.rules.single), 'someone');

      // 내가 새로 만든 항목은 바로 내 것으로 표시됩니다.
      await repo.upsertItem(RuleItem(id: repo.newItemId(), title: '새 규칙'));
      final mine = repo.currentSnapshot.rules.last;
      expect(repo.currentSnapshot.authorOf(mine), _owner.uid);

      // 역할이 바뀌면(위임) 스냅샷도 바뀝니다.
      await db.doc('teams/t1/members/${_owner.uid}').update({'role': 'member'});
      await _until(() => repo.currentSnapshot.myRole == TeamRole.member);
    });

    test('team info is cached and restored before going online', () async {
      final db = FakeFirebaseFirestore();
      await _seedTeam(db);
      final first = await _openTeamData(db, _owner.uid);
      await _until(
        () =>
            first.currentSnapshot.team != null &&
            first.currentSnapshot.myRole != null,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await first.dispose();

      final restored = TeamDataRepositoryImpl();
      addTearDown(restored.dispose);
      expect(await restored.restoreLastTeam(), 't1');
      expect(restored.currentSnapshot.team?.name, '강변');
      expect(restored.currentSnapshot.myRole, TeamRole.owner);
    });
  });

  group('Content delete permissions', () {
    test('members can only delete their own items; staff any item', () async {
      final db = FakeFirebaseFirestore();
      await _seedTeam(db);
      await _addMember(db, 'u2', 'member');
      for (final (id, author) in [('mine', 'u2'), ('theirs', 'someone')]) {
        await db.doc('teams/t1/rules/$id').set({
          'id': id,
          'title': id,
          'desc': '',
          'sortOrder': 0,
          'createdBy': author,
        });
      }

      final repo = await _openTeamData(db, 'u2');
      addTearDown(repo.dispose);
      await _until(
        () =>
            repo.currentSnapshot.myRole == TeamRole.member &&
            repo.currentSnapshot.rules.length == 2,
      );

      final bloc = RulesBloc(repository: repo);
      addTearDown(bloc.close);
      final effects = <RulesEffect>[];
      final sub = bloc.effects.listen(effects.add);
      addTearDown(sub.cancel);
      bloc.dispatch(const RulesStarted());

      RuleItem rule(String id) =>
          repo.currentSnapshot.rules.firstWhere((r) => r.id == id);

      bloc.dispatch(RulesDeleteRequested(rule('theirs')));
      await _until(() => effects.isNotEmpty);
      expect(
        effects.single,
        isA<RulesShowMessageEffect>().having(
          (e) => e.message,
          'message',
          TeamPermissions.deleteDeniedMessage,
        ),
      );

      effects.clear();
      bloc.dispatch(RulesDeleteRequested(rule('mine')));
      await _until(() => effects.isNotEmpty);
      expect(effects.single, isA<RulesConfirmDeleteEffect>());

      // 팀장이 되면 다른 사람의 항목도 지울 수 있습니다.
      await db.doc('teams/t1/members/u2').update({'role': 'owner'});
      await _until(() => repo.currentSnapshot.myRole == TeamRole.owner);
      effects.clear();
      bloc.dispatch(RulesDeleteRequested(rule('theirs')));
      await _until(() => effects.isNotEmpty);
      expect(effects.single, isA<RulesConfirmDeleteEffect>());
    });
  });

  group('TeamBloc', () {
    late FakeFirebaseFirestore db;
    late FirestoreTeamRepository teams;
    late List<String> deleteCalls;
    late List<String> checkedNames;
    late Future<bool> Function(String name) checkName;

    setUp(() async {
      db = FakeFirebaseFirestore();
      deleteCalls = [];
      checkedNames = [];
      checkName = (_) async => false;
      teams = FirestoreTeamRepository(
        firestore: db,
        inviteCodeGenerator: () => 'NEWC2345',
        deleteTeamCall: (teamId) async => deleteCalls.add(teamId),
        checkTeamNameCall: (name) {
          checkedNames.add(name);
          return checkName(name);
        },
      );
      await _seedTeam(db, memberCount: 2);
      await _addMember(db, 'u2', 'member');
    });

    Future<(TeamBloc, List<TeamEffect>, TeamDataRepositoryImpl)> start(
      String uid,
    ) async {
      final data = await _openTeamData(db, uid);
      addTearDown(data.dispose);
      await _until(() => data.currentSnapshot.myRole != null);
      final bloc = TeamBloc(
        myUid: uid,
        teamRepository: teams,
        teamDataRepository: data,
      );
      addTearDown(bloc.close);
      final effects = <TeamEffect>[];
      final sub = bloc.effects.listen(effects.add);
      addTearDown(sub.cancel);
      bloc.dispatch(const TeamStarted());
      await _until(() => bloc.state.members.length == 2);
      return (bloc, effects, data);
    }

    test('the owner accepts a join request', () async {
      await _addRequest(db, 'u3');
      final (bloc, effects, _) = await start(_owner.uid);
      await _until(() => bloc.state.requests.length == 1);

      bloc.dispatch(TeamAcceptRequested(bloc.state.requests.single));
      await _until(() => bloc.state.members.length == 3);
      await _until(() => bloc.state.requests.isEmpty);
      expect(
        effects.whereType<TeamShowMessageEffect>().single.message,
        contains('수락'),
      );
    });

    test('members do not see requests and cannot manage others', () async {
      await _addRequest(db, 'u3');
      final (bloc, effects, _) = await start('u2');
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(bloc.state.myRole, TeamRole.member);
      expect(bloc.state.requests, isEmpty);
      expect(bloc.state.canManageInviteCode, isFalse);
      bloc.dispatch(TeamRemoveMemberRequested(bloc.state.members.first));
      bloc.dispatch(const TeamDeleteRequested());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(effects, isEmpty);
    });

    test('kicking a member asks first, then removes them', () async {
      final (bloc, effects, _) = await start(_owner.uid);
      final target = bloc.state.members.firstWhere((m) => m.uid == 'u2');

      bloc.dispatch(TeamRemoveMemberRequested(target));
      await _until(() => effects.isNotEmpty);
      expect(
        effects.single,
        isA<TeamConfirmEffect>().having(
          (e) => e.action,
          'action',
          TeamConfirmAction.removeMember,
        ),
      );

      bloc.dispatch(
        TeamActionConfirmed(TeamConfirmAction.removeMember, member: target),
      );
      await _until(() => bloc.state.members.length == 1);
      expect((await db.doc('teams/t1').get()).data()!['memberCount'], 1);
    });

    test('leaving the team closes the screen', () async {
      final (bloc, effects, _) = await start('u2');

      bloc.dispatch(const TeamActionConfirmed(TeamConfirmAction.leaveTeam));
      await _until(() => effects.whereType<TeamCloseEffect>().isNotEmpty);
      expect((await db.doc('teams/t1/members/u2').get()).exists, isFalse);
    });

    test('the owner deletes the team through the Cloud Function', () async {
      final (bloc, effects, _) = await start(_owner.uid);

      bloc.dispatch(const TeamDeleteRequested());
      await _until(() => effects.isNotEmpty);
      expect((effects.single as TeamConfirmEffect).teamName, '강변');
      bloc.dispatch(const TeamActionConfirmed(TeamConfirmAction.deleteTeam));
      await _until(() => effects.whereType<TeamCloseEffect>().isNotEmpty);
      expect(deleteCalls, ['t1']);
    });

    test('rename validates the name and updates the team', () async {
      final (bloc, effects, data) = await start(_owner.uid);

      bloc.dispatch(const TeamRenameSubmitted('   '));
      await _until(() => effects.isNotEmpty);
      expect((effects.single as TeamShowMessageEffect).isError, isTrue);

      bloc.dispatch(const TeamRenameSubmitted('한강 농구회'));
      await _until(() => data.currentSnapshot.team?.name == '한강 농구회');
      await _until(() => bloc.state.team?.name == '한강 농구회');
    });

    test('renaming to a taken name asks first', () async {
      checkName = (_) async => true;
      final (bloc, effects, data) = await start(_owner.uid);

      bloc.dispatch(const TeamRenameSubmitted(' icf '));
      await _until(() => effects.isNotEmpty);
      expect(
        effects.single,
        isA<TeamConfirmDuplicateRenameEffect>().having(
          (e) => e.name,
          'name',
          'icf',
        ),
      );
      expect((await db.doc('teams/t1').get()).data()!['name'], '강변');
      await _until(() => !bloc.state.isBusy);

      bloc.dispatch(const TeamDuplicateRenameConfirmed('icf'));
      await _until(() => data.currentSnapshot.team?.name == 'icf');
    });

    test('renaming goes on when the name check fails', () async {
      checkName = (_) => Future.error(Exception('offline'));
      final (bloc, _, data) = await start(_owner.uid);

      bloc.dispatch(const TeamRenameSubmitted('한강'));
      await _until(() => data.currentSnapshot.team?.name == '한강');
      expect(checkedNames, ['한강']);
    });

    test('changing only case or spacing does not match my own team', () async {
      checkName = (_) async => true;
      final (bloc, effects, data) = await start(_owner.uid);

      bloc.dispatch(const TeamRenameSubmitted('강 변'));
      await _until(() => data.currentSnapshot.team?.name == '강 변');
      expect(checkedNames, isEmpty);
      expect(effects.whereType<TeamConfirmDuplicateRenameEffect>(), isEmpty);
    });

    test('deleting is not offered before the team document loads', () {
      const state = TeamState(myUid: 'o', myRole: TeamRole.owner);
      expect(state.canDeleteTeam, isFalse);
      expect(
        state
            .copyWith(
              team: const Team(
                id: 't1',
                name: '강변',
                ownerUid: 'o',
                inviteCode: 'OLDC2345',
              ),
            )
            .canDeleteTeam,
        isTrue,
      );
    });

    test('the screen closes when the open team closes', () async {
      final (bloc, effects, data) = await start('u2');
      expect(bloc.state.teamId, 't1');

      await data.closeTeam(clearCache: true);
      await _until(() => effects.whereType<TeamCloseEffect>().isNotEmpty);
    });
  });

  group('Team management screen', () {
    Future<TeamDataRepositoryImpl> pumpSignedIn(
      WidgetTester tester, {
      required Size size,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = FakeFirebaseFirestore();
      await db.doc('users/${_owner.uid}').set({
        'displayName': _owner.displayName,
        'termsAcceptedAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
        'termsVersion': TermsPolicy.currentVersion,
        'currentTeamId': 't1',
      });
      await _seedTeam(db);
      await _addRequest(db, 'u3');

      final data = TeamDataRepositoryImpl(
        remoteDataSource: FirestoreTeamDataSource(firestore: db),
      );
      addTearDown(data.dispose);

      await tester.pumpWidget(
        IcfApp(
          themeController: ThemeController(),
          repository: data,
          authRepository: FakeAuthRepository(initialUser: _owner),
          teamRepository: LiveTeamRepository(
            FirestoreTeamRepository(firestore: db),
          ),
          today: DateTime(2026, 12, 15),
        ),
      );
      await tester.pumpAndSettle();
      return data;
    }

    testWidgets('desktop sidebar shows the team and opens management', (
      tester,
    ) async {
      await pumpSignedIn(tester, size: const Size(1280, 900));

      final entry = find.byKey(const Key('sidebar-team'));
      expect(entry, findsOneWidget);
      expect(
        find.descendant(of: entry, matching: find.text('강변')),
        findsOneWidget,
      );
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('team-page')), findsOneWidget);
    });

    testWidgets('the owner opens team management from More and accepts', (
      tester,
    ) async {
      await pumpSignedIn(tester, size: const Size(400, 900));

      await tester.tap(find.text('더보기'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('more-team-card')), findsOneWidget);
      expect(find.text('강변'), findsOneWidget);

      await tester.tap(find.byKey(const Key('more-team-card')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('team-page')), findsOneWidget);
      expect(find.text('OLDC2345'), findsOneWidget);
      expect(find.text('신입 u3'), findsOneWidget);
      expect(find.byKey(const Key('btn-delete-team')), findsOneWidget);
      expect(find.byKey(const Key('btn-leave-team')), findsNothing);

      await tester.tap(find.byKey(const Key('btn-accept-u3')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('member-u3')), findsOneWidget);
      expect(find.byKey(const Key('request-u3')), findsNothing);
      expect(find.text("'신입 u3'님의 가입을 수락했습니다."), findsOneWidget);

      // 팀 삭제는 팀 이름을 입력해야 확인 버튼이 켜집니다.
      await tester.ensureVisible(find.byKey(const Key('btn-delete-team')));
      await tester.tap(find.byKey(const Key('btn-delete-team')));
      await tester.pumpAndSettle();
      final confirm = find.byKey(const Key('btn-confirm-action'));
      expect(tester.widget<TextButton>(confirm).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('input-confirm-text')), '강변');
      await tester.pump();
      expect(tester.widget<TextButton>(confirm).onPressed, isNotNull);
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('team-page')), findsOneWidget);
    });

    testWidgets('closing the team also closes an open dialog and the page', (
      tester,
    ) async {
      final data = await pumpSignedIn(tester, size: const Size(1280, 900));

      await tester.tap(find.byKey(const Key('sidebar-team')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn-team-rename')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('input-team-rename')), findsOneWidget);

      // 다이얼로그가 열린 채로 팀이 닫히면(내보내짐·팀 삭제) 다이얼로그와 페이지가 모두 닫힙니다.
      await tester.runAsync(() => data.closeTeam(clearCache: true));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('input-team-rename')), findsNothing);
      expect(find.byKey(const Key('team-page')), findsNothing);
    });
  });
}
