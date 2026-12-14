import 'package:team_basket/domain/entities/entities.dart';

/// ICF 6개 데이터 컬렉션에 대한 도메인 Repository 추상 인터페이스.
///
/// Presentation(`features/*`)은 오직 이 인터페이스에만 의존하며
/// Firestore / LocalCache 등 구체적인 Data 구현을 알지 못합니다.
abstract interface class IcfRepository {
  IcfSnapshot get currentSnapshot;

  Stream<IcfSnapshot> watchSnapshot();

  Future<void> loadCache();

  Future<void> initialize();

  Future<void> saveRoster(List<RosterPlayer> items);

  Future<void> saveSchedule(List<ScheduleGame> items);

  Future<void> saveSkills(List<SkillItem> items);

  Future<void> saveRules(List<RuleItem> items);

  Future<void> saveTactics(List<TacticItem> items);

  Future<void> saveLineups(List<LineupQuarter> items);

  Future<void> resetAllData();

  Future<void> dispose();
}
