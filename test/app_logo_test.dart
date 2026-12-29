import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:team_basket/core/widgets/app_logo.dart';

void main() {
  for (final (brightness, asset) in [
    (Brightness.light, AppLogo.lightAsset),
    (Brightness.dark, AppLogo.darkAsset),
  ]) {
    testWidgets('AppLogo는 ${brightness.name} 모드에 맞는 로고를 표시한다', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: const Center(child: AppLogo(size: 32, borderRadius: 6)),
        ),
      );
      await tester.pumpAndSettle();

      final image = tester.widget<Image>(find.byType(Image));
      expect((image.image as AssetImage).assetName, asset);
      // 에셋이 실제로 로드되면 대체 아이콘이 나타나지 않습니다.
      expect(find.byType(Icon), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
