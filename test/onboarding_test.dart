import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/core/theme/theme_controller.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/onboarding/onboarding.dart';
import 'package:team_basket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_repository.dart';
import 'support/live_team_repository.dart';

const _me = AuthUser(
  uid: 'google:me',
  displayName: '농구왕',
  provider: SocialProvider.google,
);

/// 정해진 순서로 초대 코드를 내주는 생성기 (충돌 재시도 검증용).
String Function() _codes(List<String> codes) {
  var i = 0;
  return () => codes[i++ % codes.length];
}

Future<void> _acceptedUser(FakeFirebaseFirestore db, {String? currentTeamId}) {
  return db.collection('users').doc(_me.uid).set({
    'displayName': _me.displayName,
    'termsAcceptedAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
    'termsVersion': TermsPolicy.currentVersion,
    'currentTeamId': currentTeamId,
  });
}

Future<void> _addMember(
  FakeFirebaseFirestore db, {
  required String teamId,
  required String uid,
  String role = 'member',
}) {
  return db.doc('teams/$teamId/members/$uid').set({
    'uid': uid,
    'teamId': teamId,
    'role': role,
    'joinedAt': Timestamp.fromDate(DateTime(2026, 12, 2)),
  });
}

Future<void> _addInviteCode(
  FakeFirebaseFirestore db, {
  required String code,
  required String teamId,
  required String teamName,
}) {
  return db.collection('inviteCodes').doc(code).set({
    'teamId': teamId,
    'teamName': teamName,
  });
}

/// 조건이 맞을 때까지 이벤트 루프를 돌립니다 (Bloc 이벤트·가짜 Firestore 스트림 처리 대기).
Future<void> _until(bool Function() condition) async {
  for (var i = 0; i < 200; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('condition not met in time');
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Onboarding use cases', () {
    test('invite codes use 8 unambiguous characters', () {
      final code = InviteCodes.generate(Random(7));
      expect(code, hasLength(8));
      for (final ch in code.split('')) {
        expect(InviteCodes.alphabet, contains(ch));
      }
      for (final ambiguous in ['0', 'O', '1', 'I']) {
        expect(InviteCodes.alphabet, isNot(contains(ambiguous)));
      }
    });

    test('normalize accepts lowercase, spaces and hyphens only when valid', () {
      expect(InviteCodes.normalize(' abcd-2345 '), 'ABCD2345');
      expect(InviteCodes.normalize('ABCD234'), isNull); // 7자
      expect(InviteCodes.normalize('ABCD2340'), isNull); // 0은 쓰지 않음
      expect(InviteCodes.normalize('ABCDO345'), isNull); // O는 쓰지 않음
    });

    test('team names must be 1 to 30 characters', () {
      expect(TeamNames.validate('   '), isNotNull);
      expect(TeamNames.validate('한강 농구회'), isNull);
      expect(TeamNames.validate('가' * 30), isNull);
      expect(TeamNames.validate('가' * 31), isNotNull);
      // 서버 함수의 teamNameKey 테스트와 같은 예시입니다.
      expect(TeamNames.keyOf(' 한강  Ballers FC '), '한강ballersfc');
      for (final name in ['ICF', 'icf', 'I C F', 'i\u3000cf']) {
        expect(TeamNames.keyOf(name), 'icf');
      }
    });

    test('pickTeamToOpen prefers the last used team, else the oldest', () {
      final members = [
        TeamMember(
          uid: 'u',
          teamId: 'late',
          role: TeamRole.member,
          joinedAt: DateTime(2026, 12, 5),
        ),
        TeamMember(
          uid: 'u',
          teamId: 'early',
          role: TeamRole.member,
          joinedAt: DateTime(2026, 12, 1),
        ),
      ];
      expect(pickTeamToOpen(const []), isNull);
      expect(pickTeamToOpen(members), 'early');
      expect(pickTeamToOpen(members, preferredTeamId: 'late'), 'late');
      expect(pickTeamToOpen(members, preferredTeamId: 'gone'), 'early');
    });

    test('activeJoinRequest prefers the newest pending request', () {
      final old = JoinRequest(
        uid: 'u',
        teamId: 'a',
        teamName: 'A',
        status: JoinRequestStatus.rejected,
        requestedAt: DateTime(2026, 12, 9),
      );
      final pending = JoinRequest(
        uid: 'u',
        teamId: 'b',
        teamName: 'B',
        status: JoinRequestStatus.pending,
        requestedAt: DateTime(2026, 12, 1),
      );
      expect(activeJoinRequest(const []), isNull);
      expect(activeJoinRequest([old, pending]), pending);
      expect(activeJoinRequest([old]), old);
    });
  });

  group('FirestoreTeamRepository', () {
    late FakeFirebaseFirestore db;

    setUp(() => db = FakeFirebaseFirestore());

    test('creates users/{uid} on first sign-in and reads it back', () async {
      final repo = FirestoreTeamRepository(firestore: db);

      final created = await repo.ensureUserProfile(_me);
      expect(created.hasAcceptedCurrentTerms, isFalse);
      final doc = await db.collection('users').doc(_me.uid).get();
      expect(doc.data()!['provider'], 'google');
      expect(doc.data()!['termsAcceptedAt'], isNull);

      await repo.acceptTerms(uid: _me.uid, version: TermsPolicy.currentVersion);
      final again = await repo.ensureUserProfile(_me);
      expect(again.hasAcceptedCurrentTerms, isTrue);
    });

    test('createTeam writes team, owner member, invite code and current team '
        'in one batch, retrying a taken code', () async {
      await _addInviteCode(
        db,
        code: 'TAKEN234',
        teamId: 'other',
        teamName: 'X',
      );
      final repo = FirestoreTeamRepository(
        firestore: db,
        inviteCodeGenerator: _codes(['TAKEN234', 'FREE2345']),
      );

      final team = await repo.createTeam(owner: _me, name: '  한강 농구회 ');

      expect(team.name, '한강 농구회');
      expect(team.inviteCode, 'FREE2345');
      final teamDoc = (await db.doc('teams/${team.id}').get()).data()!;
      expect(teamDoc['ownerUid'], _me.uid);
      expect(teamDoc['memberCount'], 1);
      expect(teamDoc['inviteCode'], 'FREE2345');
      final member = (await db.doc('teams/${team.id}/members/${_me.uid}').get())
          .data()!;
      expect(member['role'], 'owner');
      expect(member['uid'], _me.uid);
      expect(member['teamId'], team.id);
      final invite = (await db.doc('inviteCodes/FREE2345').get()).data()!;
      expect(invite['teamId'], team.id);
      expect(invite['teamName'], '한강 농구회');
      final user = (await db.doc('users/${_me.uid}').get()).data()!;
      expect(user['currentTeamId'], team.id);
      // 이미 있던 코드는 건드리지 않습니다.
      expect(
        (await db.doc('inviteCodes/TAKEN234').get()).data()!['teamId'],
        'other',
      );
    });

    test(
      'lookup, join request, re-request after rejection and delete',
      () async {
        await _addInviteCode(
          db,
          code: 'JXYN2345',
          teamId: 't1',
          teamName: '강변',
        );
        final repo = FirestoreTeamRepository(firestore: db);

        expect(await repo.lookupInviteCode('NXNE2345'), isNull);
        final invite = (await repo.lookupInviteCode('JXYN2345'))!;
        expect(invite.teamName, '강변');

        await repo.requestToJoin(user: _me, invite: invite);
        final path = 'teams/t1/joinRequests/${_me.uid}';
        var doc = (await db.doc(path).get()).data()!;
        expect(doc['status'], 'pending');
        expect(doc['uid'], _me.uid);
        expect(doc['teamName'], '강변');

        await db.doc(path).update({'status': 'rejected'});
        await repo.requestToJoin(user: _me, invite: invite);
        doc = (await db.doc(path).get()).data()!;
        expect(doc['status'], 'pending');

        await repo.deleteJoinRequest(uid: _me.uid, teamId: 't1');
        expect((await db.doc(path).get()).exists, isFalse);
      },
    );

    test('an empty result cached by the last run is confirmed by the server, '
        'but not while offline', () async {
      final online = FirestoreTeamRepository(firestore: _RestartedFirestore());
      expect(await online.watchMyMemberships(_me.uid).toList(), [isEmpty]);
      expect(await online.watchMyJoinRequests(_me.uid).toList(), [isEmpty]);

      final offline = FirestoreTeamRepository(
        firestore: _RestartedFirestore(online: false),
      );
      expect(await offline.watchMyMemberships(_me.uid).toList(), isEmpty);
    });

    test('collection group streams return only my documents', () async {
      await _addMember(db, teamId: 't1', uid: _me.uid, role: 'owner');
      await _addMember(db, teamId: 't2', uid: 'someone-else');
      await db.doc('teams/t3/joinRequests/${_me.uid}').set({
        'uid': _me.uid,
        'teamId': 't3',
        'teamName': '셋',
        'status': 'rejected',
      });
      final repo = FirestoreTeamRepository(firestore: db);

      final members = await repo.watchMyMemberships(_me.uid).first;
      expect(members.map((m) => m.teamId), ['t1']);
      expect(members.single.role, TeamRole.owner);

      final requests = await repo.watchMyJoinRequests(_me.uid).first;
      expect(requests.single.teamName, '셋');
      expect(requests.single.isRejected, isTrue);
    });
  });

  group('OnboardingBloc', () {
    late FakeFirebaseFirestore db;
    late LiveTeamRepository teams;
    late TeamDataRepositoryImpl teamData;
    late Future<bool> Function(String name) checkName;

    setUp(() {
      db = FakeFirebaseFirestore();
      checkName = (_) async => false;
      teams = LiveTeamRepository(
        FirestoreTeamRepository(
          firestore: db,
          inviteCodeGenerator: _codes(['NEWT2345']),
          checkTeamNameCall: (name) => checkName(name),
        ),
      );
      teamData = TeamDataRepositoryImpl();
    });

    OnboardingBloc build() => OnboardingBloc(
      user: _me,
      teamRepository: teams,
      teamDataRepository: teamData,
      nameCheckTimeout: const Duration(milliseconds: 50),
    )..dispatch(const OnboardingStarted());

    Future<int> teamCount() async =>
        (await db.collection('teams').get()).docs.length;

    test('a taken team name asks first, then creates on confirm', () async {
      await _acceptedUser(db);
      final checked = <String>[];
      checkName = (name) async {
        checked.add(name);
        return name == 'ICF';
      };
      final bloc = build();
      addTearDown(bloc.close);
      await _until(() => bloc.state.step == OnboardingStep.choose);

      bloc
        ..dispatch(const OnboardingCreateSelected())
        ..dispatch(const OnboardingTeamNameSubmitted(' ICF '));
      await _until(() => bloc.state.duplicateTeamName != null);
      expect(checked, ['ICF']);
      expect(bloc.state.duplicateTeamName, 'ICF');
      expect(bloc.state.isSubmitting, isFalse);
      expect(await teamCount(), 0);

      // 이름을 고치면 안내가 사라지고, 확인 없이는 만들지 않습니다.
      bloc.dispatch(const OnboardingTeamNameEdited());
      await _until(() => bloc.state.duplicateTeamName == null);
      bloc.dispatch(const OnboardingDuplicateNameConfirmed());
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(await teamCount(), 0);

      bloc.dispatch(const OnboardingTeamNameSubmitted('ICF'));
      await _until(() => bloc.state.duplicateTeamName != null);
      bloc.dispatch(const OnboardingDuplicateNameConfirmed());
      await _until(() => bloc.state.step == OnboardingStep.ready);
      expect(await teamCount(), 1);
      expect(bloc.state.duplicateTeamName, isNull);
    });

    for (final (label, check) in <(String, Future<bool> Function(String))>[
      ('fails', (_) => Future.error(Exception('down'))),
      ('hangs', (_) => Completer<bool>().future),
    ]) {
      test('team creation continues when the name check $label', () async {
        await _acceptedUser(db);
        checkName = check;
        final bloc = build();
        addTearDown(bloc.close);
        await _until(() => bloc.state.step == OnboardingStep.choose);

        bloc
          ..dispatch(const OnboardingCreateSelected())
          ..dispatch(const OnboardingTeamNameSubmitted('ICF'));
        await _until(() => bloc.state.step == OnboardingStep.ready);
        expect(await teamCount(), 1);
      });
    }

    test('signing out during the name check creates nothing', () async {
      await _acceptedUser(db);
      final answer = Completer<bool>();
      checkName = (_) => answer.future;
      final bloc = OnboardingBloc(
        user: _me,
        teamRepository: teams,
        teamDataRepository: teamData,
      )..dispatch(const OnboardingStarted());
      await _until(() => bloc.state.step == OnboardingStep.choose);
      bloc
        ..dispatch(const OnboardingCreateSelected())
        ..dispatch(const OnboardingTeamNameSubmitted('ICF'));
      await _until(() => bloc.state.isSubmitting);

      final closed = bloc.close();
      answer.complete(false);
      await closed;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(await teamCount(), 0);
      expect(teamData.currentTeamId, isNull);
    });

    test('signing out while the team is created does not open it', () async {
      await _acceptedUser(db);
      final gate = Completer<void>();
      final bloc = OnboardingBloc(
        user: _me,
        teamRepository: _SlowCreateTeamRepository(teams.inner, gate.future),
        teamDataRepository: teamData,
      )..dispatch(const OnboardingStarted());
      await _until(() => bloc.state.step == OnboardingStep.choose);
      bloc
        ..dispatch(const OnboardingCreateSelected())
        ..dispatch(const OnboardingTeamNameSubmitted('한강'));
      await _until(() => bloc.state.isSubmitting);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final closed = bloc.close();
      gate.complete();
      await closed;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(await teamCount(), 1);
      expect(teamData.currentTeamId, isNull);
    });

    test(
      'joining another team during the name check creates nothing',
      () async {
        await _acceptedUser(db);
        final answer = Completer<bool>();
        checkName = (_) => answer.future;
        final bloc = OnboardingBloc(
          user: _me,
          teamRepository: teams,
          teamDataRepository: teamData,
        )..dispatch(const OnboardingStarted());
        addTearDown(bloc.close);
        await _until(() => bloc.state.step == OnboardingStep.choose);
        bloc
          ..dispatch(const OnboardingCreateSelected())
          ..dispatch(const OnboardingTeamNameSubmitted('ICF'));
        await _until(() => bloc.state.isSubmitting);

        await _addMember(db, teamId: 't9', uid: _me.uid);
        await teams.refresh();
        await _until(() => bloc.state.step == OnboardingStep.ready);
        answer.complete(false);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(bloc.state.readyTeamId, 't9');
        expect(await teamCount(), 0);
      },
    );

    test('new user: terms → choose → create team opens and seeds it', () async {
      final bloc = build();
      addTearDown(bloc.close);

      await _until(() => bloc.state.step == OnboardingStep.terms);
      bloc.dispatch(const OnboardingTermsAccepted()); // 체크 전에는 무시
      bloc
        ..dispatch(const OnboardingTermsToggled(true))
        ..dispatch(const OnboardingTermsAccepted());
      await _until(() => bloc.state.step == OnboardingStep.choose);
      final user = (await db.doc('users/${_me.uid}').get()).data()!;
      expect(user['termsVersion'], TermsPolicy.currentVersion);

      bloc
        ..dispatch(const OnboardingCreateSelected())
        ..dispatch(const OnboardingTeamNameSubmitted(' '));
      await _until(() => bloc.state.formError != null);
      expect(bloc.state.step, OnboardingStep.createTeam);

      bloc.dispatch(const OnboardingTeamNameSubmitted('한강 농구회'));
      await _until(() => bloc.state.step == OnboardingStep.ready);

      final teamId = bloc.state.readyTeamId!;
      expect(teamData.currentTeamId, teamId);
      expect(teamData.currentSnapshot.rules, isNotEmpty); // 기본 데이터 시드
      expect(
        teamData.currentSnapshot.rules.map((r) => r.id),
        containsAll(DefaultTeamData.rules.map((r) => r.id)),
      );

      // 소속 목록 스트림이 따라와도 팀이 닫히지 않습니다.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.step, OnboardingStep.ready);
      expect(bloc.state.memberships.map((m) => m.teamId), [teamId]);
    });

    test('existing member opens the last used team directly', () async {
      await _acceptedUser(db, currentTeamId: 't2');
      await _addMember(db, teamId: 't1', uid: _me.uid);
      await _addMember(db, teamId: 't2', uid: _me.uid);
      final bloc = build();
      addTearDown(bloc.close);

      await _until(() => bloc.state.step == OnboardingStep.ready);
      expect(bloc.state.readyTeamId, 't2');
      expect(teamData.currentTeamId, 't2');
    });

    test('join by code → waiting → accepted by the owner → ready', () async {
      await _acceptedUser(db);
      await _addInviteCode(db, code: 'JXYN2345', teamId: 't1', teamName: '강변');
      final bloc = build();
      addTearDown(bloc.close);
      await _until(() => bloc.state.step == OnboardingStep.choose);

      bloc
        ..dispatch(const OnboardingJoinSelected())
        ..dispatch(const OnboardingInviteCodeSubmitted('abcd'));
      await _until(() => bloc.state.formError != null);

      bloc.dispatch(const OnboardingInviteCodeSubmitted('NXNE2345'));
      await _until(() => bloc.state.formError == '존재하지 않는 초대 코드입니다.');

      bloc.dispatch(const OnboardingInviteCodeSubmitted('jxyn-2345'));
      await _until(() => bloc.state.invitePreview != null);
      expect(bloc.state.invitePreview!.teamName, '강변');

      bloc.dispatch(const OnboardingJoinConfirmed());
      await _until(() => bloc.state.step == OnboardingStep.waiting);
      expect(bloc.state.activeRequest!.teamName, '강변');
      expect(
        (await db.doc('teams/t1/joinRequests/${_me.uid}').get()).exists,
        isTrue,
      );

      // 팀장이 수락: 요청 삭제 + 멤버 생성 (#19의 수락 트랜잭션과 같은 결과)
      await db.doc('teams/t1/joinRequests/${_me.uid}').delete();
      await _addMember(db, teamId: 't1', uid: _me.uid);
      await teams.refresh();

      await _until(() => bloc.state.step == OnboardingStep.ready);
      expect(teamData.currentTeamId, 't1');
    });

    test(
      'rejected request shows notice and acknowledging returns to choose',
      () async {
        await _acceptedUser(db);
        await db.doc('teams/t1/joinRequests/${_me.uid}').set({
          'uid': _me.uid,
          'teamId': 't1',
          'teamName': '강변',
          'status': 'pending',
        });
        final bloc = build();
        addTearDown(bloc.close);
        await _until(() => bloc.state.step == OnboardingStep.waiting);

        await db.doc('teams/t1/joinRequests/${_me.uid}').update({
          'status': 'rejected',
        });
        await teams.refresh();
        await _until(() => bloc.state.activeRequest?.isRejected ?? false);

        bloc.dispatch(const OnboardingJoinRequestDismissed());
        await _until(() => bloc.state.step == OnboardingStep.choose);
        expect(
          (await db.doc('teams/t1/joinRequests/${_me.uid}').get()).exists,
          isFalse,
        );
      },
    );

    test('membership arriving while on the join screen opens that team '
        'without sending a request', () async {
      await _acceptedUser(db);
      await _addInviteCode(db, code: 'MYNE2345', teamId: 't9', teamName: '내팀');
      final bloc = build();
      addTearDown(bloc.close);
      await _until(() => bloc.state.step == OnboardingStep.choose);

      // 다른 기기에서 이미 가입된 상태를 흉내 내기 위해 스트림 반영 전에 상태만 맞춥니다.
      bloc.dispatch(
        const OnboardingMembershipsChanged([
          TeamMember(uid: 'google:me', teamId: 't9', role: TeamRole.member),
        ]),
      );
      await _until(() => bloc.state.step == OnboardingStep.ready);
      expect(bloc.state.readyTeamId, 't9');
      expect(
        (await db.doc('teams/t9/joinRequests/${_me.uid}').get()).exists,
        isFalse,
      );
    });

    test(
      'being removed from the team closes it and clears its cache',
      () async {
        await _acceptedUser(db);
        await _addMember(db, teamId: 't1', uid: _me.uid);
        final bloc = build();
        addTearDown(bloc.close);
        await _until(() => bloc.state.step == OnboardingStep.ready);
        await teamData.upsertItem(
          const RuleItem(id: 'r1', title: '규칙', desc: ''),
        );
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getKeys().any((k) => k.startsWith('tb_t1_')), isTrue);

        await db.doc('teams/t1/members/${_me.uid}').delete();
        await teams.refresh();

        await _until(() => bloc.state.step == OnboardingStep.choose);
        expect(teamData.currentTeamId, isNull);
        expect(prefs.getKeys().any((k) => k.startsWith('tb_t1_')), isFalse);
      },
    );

    test(
      'restored team cache is shown at once and kept while offline',
      () async {
        SharedPreferences.setMockInitialValues({'tb_current_team': 't1'});
        await teamData.restoreLastTeam();
        final failing = _OfflineTeamRepository();
        final bloc = OnboardingBloc(
          user: _me,
          teamRepository: failing,
          teamDataRepository: teamData,
        );
        addTearDown(bloc.close);

        expect(bloc.state.step, OnboardingStep.ready);
        bloc.dispatch(const OnboardingStarted());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(bloc.state.step, OnboardingStep.ready);
        expect(bloc.state.readyTeamId, 't1');
      },
    );

    test(
      'restored team cache opens remote sync once membership is confirmed',
      () async {
        SharedPreferences.setMockInitialValues({'tb_current_team': 't1'});
        await _acceptedUser(db, currentTeamId: 't1');
        await _addMember(db, teamId: 't1', uid: _me.uid);
        final spy = _SpyTeamData(teamData);
        await spy.restoreLastTeam();
        final bloc = OnboardingBloc(
          user: _me,
          teamRepository: teams,
          teamDataRepository: spy,
        );
        addTearDown(bloc.close);
        expect(bloc.state.step, OnboardingStep.ready); // 캐시를 바로 보여 줌

        bloc.dispatch(const OnboardingStarted());
        await _until(() => bloc.state.memberships.isNotEmpty);

        // 캐시 복원만으로는 원격 구독·저장이 꺼져 있으므로 반드시 열어야 합니다.
        expect(spy.openCalls, contains(('t1', _me.uid)));
        expect(bloc.state.step, OnboardingStep.ready);
        expect(spy.currentTeamId, 't1');
      },
    );

    test('restored team is closed and its cache cleared when re-consent '
        'reveals no membership', () async {
      SharedPreferences.setMockInitialValues({
        'tb_current_team': 't1',
        'tb_t1_rules': '[{"id":"r1","title":"old","desc":""}]',
      });
      await db.collection('users').doc(_me.uid).set({
        'termsAcceptedAt': Timestamp.fromDate(DateTime(2025, 1, 1)),
        'termsVersion': 'old-version',
      });
      await teamData.restoreLastTeam();
      final bloc = build();
      addTearDown(bloc.close);

      await _until(() => bloc.state.step == OnboardingStep.terms);
      bloc
        ..dispatch(const OnboardingTermsToggled(true))
        ..dispatch(const OnboardingTermsAccepted());
      await _until(() => bloc.state.step == OnboardingStep.choose);

      expect(teamData.currentTeamId, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().any((k) => k.startsWith('tb_t1_')), isFalse);
      expect(prefs.getString('tb_current_team'), isNull);
    });

    test('editing the code after a lookup clears the previewed team', () async {
      await _acceptedUser(db);
      await _addInviteCode(db, code: 'JXYN2345', teamId: 't1', teamName: '강변');
      final bloc = build();
      addTearDown(bloc.close);
      await _until(() => bloc.state.step == OnboardingStep.choose);

      bloc
        ..dispatch(const OnboardingJoinSelected())
        ..dispatch(const OnboardingInviteCodeSubmitted('JXYN2345'));
      await _until(() => bloc.state.invitePreview != null);

      bloc
        ..dispatch(const OnboardingInviteCodeEdited())
        ..dispatch(const OnboardingJoinConfirmed()); // 미리보기가 없으니 무시
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(bloc.state.invitePreview, isNull);
      expect(bloc.state.step, OnboardingStep.joinTeam);
      expect(
        (await db.doc('teams/t1/joinRequests/${_me.uid}').get()).exists,
        isFalse,
      );
    });

    test('offline without a team shows retry instead of loading forever, '
        'then recovers when data arrives', () async {
      await _acceptedUser(db);
      final silent = _SilentTeamRepository(
        FirestoreTeamRepository(firestore: db),
      );
      final bloc = OnboardingBloc(
        user: _me,
        teamRepository: silent,
        teamDataRepository: teamData,
        loadTimeout: const Duration(milliseconds: 50),
      )..dispatch(const OnboardingStarted());
      addTearDown(bloc.close);

      await _until(() => bloc.state.step == OnboardingStep.failure);
      expect(bloc.state.failureMessage, contains('네트워크'));

      silent
        ..emitMemberships(const [])
        ..emitRequests(const []);
      await _until(() => bloc.state.step == OnboardingStep.choose);
    });

    test('failure without a cached team shows retry', () async {
      final bloc = OnboardingBloc(
        user: _me,
        teamRepository: _OfflineTeamRepository(),
        teamDataRepository: teamData,
      )..dispatch(const OnboardingStarted());
      addTearDown(bloc.close);

      await _until(() => bloc.state.step == OnboardingStep.failure);
      expect(bloc.state.failureMessage, contains('네트워크'));
    });
  });

  group('IcfApp onboarding gate', () {
    Future<void> pumpApp(
      WidgetTester tester,
      FakeFirebaseFirestore db, {
      AuthUser? signedIn,
    }) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        IcfApp(
          themeController: ThemeController(),
          authRepository: FakeAuthRepository(initialUser: signedIn),
          teamRepository: LiveTeamRepository(
            FirestoreTeamRepository(
              firestore: db,
              inviteCodeGenerator: _codes(['APPT2345']),
              checkTeamNameCall: (name) async => name == 'ICF',
            ),
          ),
          today: DateTime(2026, 12, 15),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('first sign-in: terms → create team → home', (tester) async {
      final db = FakeFirebaseFirestore();
      await pumpApp(tester, db);

      await tester.tap(find.byKey(const Key('btn-login-google')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('onboarding-terms')), findsOneWidget);
      expect(find.byKey(const Key('mobile-bottom-nav')), findsNothing);
      await tester.tap(find.byKey(const Key('terms-checkbox')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn-terms-accept')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('onboarding-choose')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn-choose-create')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('input-team-name')),
        '한강 농구회',
      );
      await tester.tap(find.byKey(const Key('btn-create-team')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('onboarding-page')), findsNothing);
      expect(find.byKey(const Key('mobile-bottom-nav')), findsOneWidget);
      expect(find.text("'한강 농구회' 팀을 만들었습니다."), findsOneWidget);
      final teams = await db.collection('teams').get();
      expect(teams.docs.single.data()['name'], '한강 농구회');
      expect(teams.docs.single.data()['nameKey'], '한강농구회');
    });

    testWidgets('a taken team name offers the invite code or creating anyway', (
      tester,
    ) async {
      final db = FakeFirebaseFirestore();
      await _acceptedUser(db);
      await pumpApp(tester, db, signedIn: _me);

      Future<void> submitTakenName() async {
        await tester.tap(find.byKey(const Key('btn-choose-create')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('input-team-name')), 'ICF');
        await tester.tap(find.byKey(const Key('btn-create-team')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('duplicate-name-notice')), findsOneWidget);
      }

      await submitTakenName();
      await tester.tap(find.byKey(const Key('btn-duplicate-join')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('onboarding-join')), findsOneWidget);
      expect((await db.collection('teams').get()).docs, isEmpty);

      await tester.tap(find.byKey(const Key('btn-onboarding-back')));
      await tester.pumpAndSettle();
      await submitTakenName();
      await tester.tap(find.byKey(const Key('btn-duplicate-create')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('mobile-bottom-nav')), findsOneWidget);
      expect((await db.collection('teams').get()).docs, hasLength(1));
    });

    testWidgets('join by invite code shows the waiting screen and can cancel', (
      tester,
    ) async {
      final db = FakeFirebaseFirestore();
      await _acceptedUser(db);
      await _addInviteCode(db, code: 'JXYN2345', teamId: 't1', teamName: '강변');
      await pumpApp(tester, db, signedIn: _me);

      await tester.tap(find.byKey(const Key('btn-choose-join')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('input-invite-code')),
        'jxyn2345',
      );
      await tester.tap(find.byKey(const Key('btn-lookup-code')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('invite-preview')), findsOneWidget);
      expect(find.text('강변'), findsOneWidget);

      // 코드를 고치면 미리보기가 사라지고 다시 확인해야 합니다.
      await tester.enterText(
        find.byKey(const Key('input-invite-code')),
        'jxyn234',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('invite-preview')), findsNothing);
      expect(find.byKey(const Key('btn-lookup-code')), findsOneWidget);

      // 공백·하이픈이 섞여도 잘리지 않습니다.
      await tester.enterText(
        find.byKey(const Key('input-invite-code')),
        'JXYN - 2345',
      );
      await tester.tap(find.byKey(const Key('btn-lookup-code')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('invite-preview')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn-join-confirm')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('onboarding-waiting')), findsOneWidget);
      expect(find.byKey(const Key('mobile-bottom-nav')), findsNothing);

      await tester.tap(find.byKey(const Key('btn-cancel-request')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('onboarding-choose')), findsOneWidget);
      expect(
        (await db.doc('teams/t1/joinRequests/${_me.uid}').get()).exists,
        isFalse,
      );
    });

    testWidgets('onboarding screen offers sign-out', (tester) async {
      final db = FakeFirebaseFirestore();
      await pumpApp(tester, db, signedIn: _me);

      expect(find.byKey(const Key('onboarding-terms')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn-onboarding-sign-out')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn-sign-out-confirm')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login-page')), findsOneWidget);
    });
  });
}

/// 팀 만들기 응답을 [gate]까지 늦추는 Repository (만드는 중 로그아웃 검증용).
class _SlowCreateTeamRepository extends LiveTeamRepository {
  _SlowCreateTeamRepository(super.inner, this.gate);

  final Future<void> gate;

  @override
  Future<Team> createTeam({
    required AuthUser owner,
    required String name,
  }) async {
    await gate;
    return super.createTeam(owner: owner, name: name);
  }
}

/// 앱을 다시 켰을 때의 Firestore: 지난 실행의 빈 결과를 캐시에서 먼저 주고,
/// 서버 확인은 메타데이터만 바뀐 이벤트로 보냅니다 (실제 SDK 동작).
class _RestartedFirestore extends Fake implements FirebaseFirestore {
  _RestartedFirestore({this.online = true});

  final bool online;

  @override
  Query<Map<String, dynamic>> collectionGroup(String path) =>
      _RestartedQuery(online);
}

// ignore: subtype_of_sealed_class
class _RestartedQuery extends Fake implements Query<Map<String, dynamic>> {
  _RestartedQuery(this.online);

  final bool online;

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => this;

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => Stream.fromIterable([
    _EmptySnapshot(isFromCache: true),
    if (online && includeMetadataChanges) _EmptySnapshot(isFromCache: false),
  ]);
}

class _EmptySnapshot extends Fake
    implements QuerySnapshot<Map<String, dynamic>> {
  _EmptySnapshot({required bool isFromCache})
    : metadata = _Metadata(isFromCache);

  @override
  final SnapshotMetadata metadata;

  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs => const [];
}

class _Metadata extends Fake implements SnapshotMetadata {
  _Metadata(this.isFromCache);

  @override
  final bool isFromCache;
}

/// 네트워크에 연결할 수 없는 상황을 흉내 내는 Repository.
class _OfflineTeamRepository implements TeamRepository {
  static const _error = TeamException('사용자 정보를 불러오지 못했습니다 (네트워크에 연결할 수 없습니다).');

  @override
  Future<UserProfile> ensureUserProfile(AuthUser user) => Future.error(_error);

  @override
  Stream<List<TeamMember>> watchMyMemberships(String uid) =>
      Stream.error(_error);

  @override
  Stream<List<JoinRequest>> watchMyJoinRequests(String uid) =>
      Stream.error(_error);

  @override
  Future<void> acceptTerms({required String uid, required String version}) =>
      Future.error(_error);

  @override
  Future<void> setCurrentTeam({required String uid, required String teamId}) =>
      Future.error(_error);

  @override
  Future<Team> createTeam({required AuthUser owner, required String name}) =>
      Future.error(_error);

  @override
  Future<InviteCodeInfo?> lookupInviteCode(String code) => Future.error(_error);

  @override
  Future<void> requestToJoin({
    required AuthUser user,
    required InviteCodeInfo invite,
  }) => Future.error(_error);

  @override
  Future<void> deleteJoinRequest({
    required String uid,
    required String teamId,
  }) => Future.error(_error);
  @override
  Stream<List<TeamMember>> watchMembers(String teamId) => Stream.error(_error);

  @override
  Stream<List<JoinRequest>> watchPendingJoinRequests(String teamId) =>
      Stream.error(_error);

  @override
  Future<void> acceptJoinRequest({required JoinRequest request}) =>
      Future.error(_error);

  @override
  Future<void> rejectJoinRequest({
    required JoinRequest request,
    required String decidedBy,
  }) => Future.error(_error);

  @override
  Future<String> regenerateInviteCode(String teamId) => Future.error(_error);

  @override
  Future<void> renameTeam({required String teamId, required String name}) =>
      Future.error(_error);

  @override
  Future<void> removeMember({required String teamId, required String uid}) =>
      Future.error(_error);

  @override
  Future<void> transferOwnership({
    required String teamId,
    required String fromUid,
    required String toUid,
  }) => Future.error(_error);

  @override
  Future<bool> isTeamNameTaken(String name) => Future.error(_error);

  @override
  Future<void> deleteTeam(String teamId) => Future.error(_error);
}

/// `openTeam` 호출을 기록하는 [TeamDataRepository] (원격 동기화가 열렸는지 확인용).
class _SpyTeamData implements TeamDataRepository {
  _SpyTeamData(this.inner);

  final TeamDataRepository inner;
  final openCalls = <(String, String)>[];

  @override
  Future<void> openTeam({required String teamId, required String uid}) {
    openCalls.add((teamId, uid));
    return inner.openTeam(teamId: teamId, uid: uid);
  }

  @override
  TeamSnapshot get currentSnapshot => inner.currentSnapshot;

  @override
  Stream<TeamSnapshot> watchSnapshot() => inner.watchSnapshot();

  @override
  String? get currentTeamId => inner.currentTeamId;

  @override
  Future<String?> restoreLastTeam() => inner.restoreLastTeam();

  @override
  Future<void> closeTeam({bool clearCache = false}) =>
      inner.closeTeam(clearCache: clearCache);

  @override
  String newItemId() => inner.newItemId();

  @override
  Future<void> upsertItem(TeamDataItem item) => inner.upsertItem(item);

  @override
  Future<void> upsertItems(List<TeamDataItem> items) =>
      inner.upsertItems(items);

  @override
  Future<void> deleteItem(TeamDataKey key, String id) =>
      inner.deleteItem(key, id);

  @override
  Future<void> seedDefaultData() => inner.seedDefaultData();

  @override
  Future<void> dispose() => inner.dispose();
}

/// 소속 팀·가입 요청 스트림이 아무것도 보내지 않는 상황(빈 오프라인 캐시)을 흉내 냅니다.
class _SilentTeamRepository extends LiveTeamRepository {
  _SilentTeamRepository(super.inner);

  final _members = StreamController<List<TeamMember>>.broadcast();
  final _requests = StreamController<List<JoinRequest>>.broadcast();

  void emitMemberships(List<TeamMember> list) => _members.add(list);
  void emitRequests(List<JoinRequest> list) => _requests.add(list);

  @override
  Stream<List<TeamMember>> watchMyMemberships(String uid) => _members.stream;

  @override
  Stream<List<JoinRequest>> watchMyJoinRequests(String uid) => _requests.stream;
}
