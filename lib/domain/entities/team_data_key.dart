/// 팀 데이터 6종의 Firestore 하위 컬렉션 키.
///
/// 경로: `teams/{teamId}/{collection}/{itemId}` (`docs/team-data-design.md` 4.6장).
/// 이름은 옛 ICF 프로젝트 `icf-data`의 문서 ID와 같아 이전 스크립트(#26)가 그대로 매핑할 수 있습니다.
enum TeamDataKey {
  roster('roster'),
  schedule('schedule'),
  skills('skills'),
  rules('rules'),
  tactics('tactics'),
  lineups('lineups');

  const TeamDataKey(this.collection);

  /// `teams/{teamId}/` 아래 하위 컬렉션 이름.
  final String collection;
}

/// 팀 데이터 6종 엔티티의 공통 인터페이스.
///
/// 항목 1개가 Firestore 문서 1개에 대응하며, [dataKey]로 저장 위치를 스스로 알려
/// Repository가 종류별 메서드 없이 항목 단위로 저장·삭제할 수 있게 합니다.
abstract interface class TeamDataItem {
  /// 문서 ID와 동일한 항목 ID.
  String get id;

  /// 이 항목이 속한 하위 컬렉션.
  TeamDataKey get dataKey;

  /// Firestore에 저장할 항목 고유 필드 (옛 ICF `icf-data` 항목 스키마와 동일).
  Map<String, dynamic> toFirestoreJson();
}
