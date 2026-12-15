import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/core/layout/nav_tab.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/more/more.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/team_data_fixtures.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('IcfTab mobile 5-tab mapping', () {
    test('desktopTabs has 6 direct items and mobileTabs has 5 items', () {
      expect(IcfTab.desktopTabs, [
        IcfTab.dashboard,
        IcfTab.schedule,
        IcfTab.tactics,
        IcfTab.skills,
        IcfTab.rules,
        IcfTab.roster,
      ]);
      expect(IcfTab.mobileTabs, [
        IcfTab.dashboard,
        IcfTab.schedule,
        IcfTab.tactics,
        IcfTab.roster,
        IcfTab.more,
      ]);
    });

    test('skills and rules map to More index and are flagged as sub-tabs', () {
      expect(IcfTab.dashboard.mobileNavIndex, 0);
      expect(IcfTab.schedule.mobileNavIndex, 1);
      expect(IcfTab.tactics.mobileNavIndex, 2);
      expect(IcfTab.roster.mobileNavIndex, 3);
      expect(IcfTab.more.mobileNavIndex, 4);
      expect(IcfTab.skills.mobileNavIndex, 4);
      expect(IcfTab.rules.mobileNavIndex, 4);

      expect(IcfTab.skills.isMoreSubTab, isTrue);
      expect(IcfTab.rules.isMoreSubTab, isTrue);
      expect(IcfTab.more.isMoreSubTab, isFalse);
      expect(IcfTab.dashboard.isMoreSubTab, isFalse);
    });
  });

  group('MoreBloc', () {
    test(
      'reflects skill progress, rules count, and emits navigation effect',
      () async {
        final repo = TeamDataRepositoryImpl();
        addTearDown(repo.dispose);

        await replaceItems(repo, TeamDataKey.skills, const [
          SkillItem(id: 's1', category: '드리블', name: '크로스오버', checked: true),
          SkillItem(id: 's2', category: '슈팅', name: '캐치앤슛', checked: false),
        ]);
        await replaceItems(repo, TeamDataKey.rules, const [
          RuleItem(id: 'r1', title: '쿼터 7분', desc: '막판 1분 데드타임'),
        ]);

        final bloc = MoreBloc(repository: repo)..dispatch(const MoreStarted());
        addTearDown(bloc.close);

        await Future<void>.delayed(Duration.zero);

        expect(bloc.state.totalSkills, 2);
        expect(bloc.state.completedSkills, 1);
        expect(bloc.state.skillCompletionPercent, 50);
        expect(bloc.state.rulesCount, 1);

        final effectsFuture = expectLater(
          bloc.effects,
          emits(
            isA<MoreNavigateToTabEffect>().having(
              (e) => e.tab,
              'tab',
              IcfTab.rules,
            ),
          ),
        );
        bloc.dispatch(const MoreOpenTabRequested(IcfTab.rules));
        await effectsFuture;
      },
    );
  });
}
