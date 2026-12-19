import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/widgets/evidence_strip.dart';

Evidence _photo(String id) => Evidence(
  id: id,
  inspectionId: 'INS-1',
  kind: EvidenceKind.photo,
  storage: EvidenceStorage.asset,
  path: 'assets/mock/incident_missing_vest.jpg',
  capturedAt: DateTime(2026),
);

void main() {
  testWidgets('tapping a photo opens it full screen and it can be swiped', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(body: EvidenceStrip(items: [_photo('A'), _photo('B')])),
      ),
    );
    expect(find.text('Foto 1 de 2'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Foto de evidencia').first);
    await tester.pumpAndSettle();
    expect(find.text('Foto 1 de 2'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Foto 2 de 2'), findsOneWidget);
  });
}
