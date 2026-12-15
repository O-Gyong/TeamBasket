import 'package:team_basket/domain/domain.dart';

/// 테스트 픽스처: [repository]의 [key] 종류 항목을 [items]로 통째로 교체합니다.
///
/// 공개 API(`deleteItem` → `upsertItems`)만 사용하므로 실제 저장 경로를 그대로 거칩니다.
/// 기존 항목을 모두 지운 뒤 추가하므로 [items] 순서가 곧 정렬 순서가 됩니다.
Future<void> replaceItems(
  TeamDataRepository repository,
  TeamDataKey key,
  List<TeamDataItem> items,
) async {
  final existing = repository.currentSnapshot
      .itemsOf(key)
      .map((item) => item.id)
      .toList(growable: false);
  for (final id in existing) {
    await repository.deleteItem(key, id);
  }
  await repository.upsertItems(items);
}
