import 'package:flutter_test/flutter_test.dart';
import 'package:leaflet/src/core/species.dart';
import 'package:leaflet/src/ml/leaf_classifier.dart';
import 'package:leaflet/src/state/scan_session.dart';
import 'package:leaflet/src/theme/app_theme.dart';
import 'package:leaflet/src/ui/widgets/result_panel.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const mango = Species(
    id: 6,
    key: 'mango',
    englishName: 'Mango',
    localName: 'আম',
  );
  const papaya = Species(id: 9, key: 'papaya', englishName: 'Papaya');

  Widget wrap(Widget child) => MaterialApp(
    theme: buildAppTheme(),
    home: Scaffold(
      backgroundColor: AppColors.background,
      body: Center(child: child),
    ),
  );

  testWidgets('renders a locked match with alternatives', (tester) async {
    const snapshot = ScanSnapshot(
      top: [
        Prediction(species: mango, score: 0.91),
        Prediction(species: papaya, score: 0.05),
      ],
      locked: Prediction(species: mango, score: 0.91),
      hasSamples: true,
    );

    await tester.pumpWidget(
      wrap(const ResultPanel(snapshot: snapshot, threshold: 0.6)),
    );
    await tester.pumpAndSettle();

    expect(find.text('MATCH FOUND'), findsOneWidget);
    expect(find.text('Mango'), findsOneWidget);
    expect(find.text('আম'), findsOneWidget);
    expect(find.text('Papaya'), findsOneWidget);
    expect(find.text('91%'), findsOneWidget);
    expect(find.text('5%'), findsOneWidget);
  });

  testWidgets('shows a low confidence guess instead of a match', (
    tester,
  ) async {
    const snapshot = ScanSnapshot(
      top: [Prediction(species: papaya, score: 0.4)],
      hasSamples: true,
    );

    await tester.pumpWidget(
      wrap(const ResultPanel(snapshot: snapshot, threshold: 0.6)),
    );
    await tester.pumpAndSettle();

    expect(find.text('LOW CONFIDENCE'), findsOneWidget);
    expect(find.text('Papaya'), findsOneWidget);
    expect(find.text('80%'), findsNothing);
  });

  testWidgets('invites the user to aim before any frame arrives', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const ResultPanel(snapshot: ScanSnapshot(), threshold: 0.6)),
    );
    await tester.pumpAndSettle();

    expect(find.text('GETTING READY'), findsOneWidget);
    expect(find.text('Point at a leaf'), findsOneWidget);
  });
}
