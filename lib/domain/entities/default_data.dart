import 'package:team_basket/domain/entities/lineup_quarter.dart';
import 'package:team_basket/domain/entities/rule_item.dart';
import 'package:team_basket/domain/entities/skill_item.dart';
import 'package:team_basket/domain/entities/tactic_item.dart';

/// Firestore `icf-data` 컬렉션의 6개 고정 문서 키 (`js/data.js` `DATA_KEYS` 1:1 매핑).
enum IcfDataKey {
  roster('roster'),
  schedule('schedule'),
  skills('skills'),
  rules('rules'),
  tactics('tactics'),
  lineups('lineups');

  const IcfDataKey(this.docId);

  final String docId;

  /// 기존 웹 `localStorage` 키(`hoop_<key>`)와 동일한 로컬 캐시 키.
  String get cacheKey => 'hoop_$docId';
}

/// 빈 Firestore 최초 시드 및 데이터 초기화용 기본값 (`js/data.js` 1:1 매핑).
class DefaultIcfData {
  const DefaultIcfData._();

  static const List<SkillItem> skills = [
    SkillItem(
      id: 'k1',
      category: '슈팅',
      name: '자유투 루틴화',
      desc: '자유투 성공률 75% 이상 유지하기',
      checked: true,
    ),
    SkillItem(
      id: 'k2',
      category: '슈팅',
      name: '캐치 앤 슛',
      desc: '무빙 후 정지 상태에서 빠른 릴리즈 슛',
      checked: false,
    ),
    SkillItem(
      id: 'k3',
      category: '드리블',
      name: '크로스오버',
      desc: '낮고 빠른 볼 전환으로 상대 중심 무너뜨리기',
      checked: true,
    ),
    SkillItem(
      id: 'k4',
      category: '드리블',
      name: '비하인드 백/레그스루',
      desc: '압박 수비 상황에서 안정적으로 볼 소유하기',
      checked: false,
    ),
    SkillItem(
      id: 'k5',
      category: '패스',
      name: '엔트리 패스',
      desc: '포스트업한 센터에게 적시에 볼 찔러넣기',
      checked: false,
    ),
    SkillItem(
      id: 'k6',
      category: '패스',
      name: '바운스 패스',
      desc: '밀착 수비 발밑 공간을 노리는 기본 바운드 패스',
      checked: true,
    ),
    SkillItem(
      id: 'k7',
      category: '수비',
      name: '대인 방어 슬라이드 step',
      desc: '돌파하는 상대의 길을 선점하는 잔발 스텝 수비',
      checked: false,
    ),
    SkillItem(
      id: 'k8',
      category: '수비',
      name: '박스아웃 & 리바운드',
      desc: '슛 시도 시 상대를 엉덩이로 밀어내고 리바운드 사수',
      checked: true,
    ),
    SkillItem(
      id: 'k9',
      category: '팀 전술',
      name: '2-3 지역방어 로테이션',
      desc: '외곽 패스 이동에 따라 신속하게 자리를 메우는 팀 로테이션',
      checked: false,
    ),
    SkillItem(
      id: 'k10',
      category: '팀 전술',
      name: '픽 앤 롤 (Pick & Roll)',
      desc: '스크리너와 핸들러의 유기적인 연계 오펜스',
      checked: false,
    ),
  ];

  static const List<RuleItem> rules = [
    RuleItem(
      id: 'u1',
      title: '경기 시간',
      desc: '7분 4Q 경기(2심) / 1~3쿼터 1분 데드 적용, 4쿼터 2분 풀데드 적용',
    ),
    RuleItem(id: 'u2', title: '경기구', desc: '몰텐 BG4550'),
    RuleItem(
      id: 'u3',
      title: '파울 누적 퇴장',
      desc: '개인 파울 5회 퇴장 (테크니컬 파울 2회 즉시 퇴장)',
    ),
  ];

  static const List<LineupQuarter> lineups = [
    LineupQuarter(id: 'q1', quarter: '1쿼터', players: ''),
    LineupQuarter(id: 'q2', quarter: '2쿼터', players: ''),
    LineupQuarter(id: 'q3', quarter: '3쿼터', players: ''),
    LineupQuarter(id: 'q4', quarter: '4쿼터', players: ''),
  ];

  static const List<TacticToken> halfCourtTokens = [
    TacticToken(
      id: 'token-off-pg',
      label: '1',
      role: 'PG (포인트 가드)',
      type: 'offense',
      x: 60,
      y: 38,
    ),
    TacticToken(
      id: 'token-off-sg',
      label: '2',
      role: 'SG (슈팅 가드)',
      type: 'offense',
      x: 48,
      y: 77,
    ),
    TacticToken(
      id: 'token-off-sf',
      label: '3',
      role: 'SF (스몰 포워드)',
      type: 'offense',
      x: 43,
      y: 12,
    ),
    TacticToken(
      id: 'token-off-pf',
      label: '4',
      role: 'PF (파워 포워드)',
      type: 'offense',
      x: 35,
      y: 58,
    ),
    TacticToken(
      id: 'token-off-c',
      label: '5',
      role: 'C (센터)',
      type: 'offense',
      x: 35,
      y: 92,
    ),
    TacticToken(
      id: 'token-def-d1',
      label: '1',
      role: '수비 1',
      type: 'defense',
      x: 52,
      y: 39,
    ),
    TacticToken(
      id: 'token-def-d2',
      label: '2',
      role: '수비 2',
      type: 'defense',
      x: 48,
      y: 69,
    ),
    TacticToken(
      id: 'token-def-d3',
      label: '3',
      role: '수비 3',
      type: 'defense',
      x: 28,
      y: 13,
    ),
    TacticToken(
      id: 'token-def-d4',
      label: '4',
      role: '수비 4',
      type: 'defense',
      x: 32,
      y: 50,
    ),
    TacticToken(
      id: 'token-def-d5',
      label: '5',
      role: '수비 5',
      type: 'defense',
      x: 32,
      y: 85,
    ),
    TacticToken(
      id: 'token-ball',
      label: '🏀',
      role: '볼',
      type: 'ball',
      x: 63,
      y: 34,
    ),
  ];

  static const List<TacticToken> fullCourtTokens = [
    TacticToken(
      id: 'token-off-pg',
      label: '1',
      role: 'PG (포인트 가드)',
      type: 'offense',
      x: 30,
      y: 38,
    ),
    TacticToken(
      id: 'token-off-sg',
      label: '2',
      role: 'SG (슈팅 가드)',
      type: 'offense',
      x: 24,
      y: 77,
    ),
    TacticToken(
      id: 'token-off-sf',
      label: '3',
      role: 'SF (스몰 포워드)',
      type: 'offense',
      x: 22,
      y: 12,
    ),
    TacticToken(
      id: 'token-off-pf',
      label: '4',
      role: 'PF (파워 포워드)',
      type: 'offense',
      x: 18,
      y: 58,
    ),
    TacticToken(
      id: 'token-off-c',
      label: '5',
      role: 'C (센터)',
      type: 'offense',
      x: 18,
      y: 92,
    ),
    TacticToken(
      id: 'token-def-d1',
      label: '1',
      role: '수비 1',
      type: 'defense',
      x: 26,
      y: 39,
    ),
    TacticToken(
      id: 'token-def-d2',
      label: '2',
      role: '수비 2',
      type: 'defense',
      x: 24,
      y: 69,
    ),
    TacticToken(
      id: 'token-def-d3',
      label: '3',
      role: '수비 3',
      type: 'defense',
      x: 14,
      y: 13,
    ),
    TacticToken(
      id: 'token-def-d4',
      label: '4',
      role: '수비 4',
      type: 'defense',
      x: 16,
      y: 50,
    ),
    TacticToken(
      id: 'token-def-d5',
      label: '5',
      role: '수비 5',
      type: 'defense',
      x: 16,
      y: 85,
    ),
    TacticToken(
      id: 'token-ball',
      label: '🏀',
      role: '볼',
      type: 'ball',
      x: 32,
      y: 34,
    ),
  ];

  static List<Map<String, dynamic>> defaultJsonItems(IcfDataKey key) {
    return switch (key) {
      IcfDataKey.roster => const [],
      IcfDataKey.schedule => const [],
      IcfDataKey.skills => skills.map((e) => e.toFirestoreJson()).toList(),
      IcfDataKey.rules => rules.map((e) => e.toFirestoreJson()).toList(),
      IcfDataKey.tactics => const [],
      IcfDataKey.lineups => lineups.map((e) => e.toFirestoreJson()).toList(),
    };
  }
}
