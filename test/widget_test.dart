import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:retrohu_no_map/app/app.dart';
import 'package:retrohu_no_map/core/widgets/glass_panel.dart';
import 'package:retrohu_no_map/features/rpm/widgets/rpm_gauge.dart';
import 'package:retrohu_no_map/features/speedometer/widgets/speedometer_gauge.dart';

void main() {
  testWidgets('RetroHU Phase 2 dashboard renders', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const RetroHuApp());
    await tester.pumpAndSettle();

    expect(find.text('LOCAL MP3'), findsOneWidget);
    expect(find.text('AUDIO SPECTRUM'), findsNothing);
    expect(find.text('READY'), findsNothing);
    expect(find.text('KM/H'), findsOneWidget);
    expect(find.text('RPM ×1000'), findsOneWidget);
    expect(find.text('ALT'), findsOneWidget);
    expect(find.text('VOLTAGE'), findsOneWidget);
    expect(find.text('COOLANT'), findsOneWidget);
    expect(find.text('THROTTLE'), findsOneWidget);
    expect(find.text('WEATHER'), findsOneWidget);
    expect(find.text('GPS'), findsOneWidget);
    expect(find.text('OBD-II'), findsNWidgets(2));
    expect(find.text('SEARCHING'), findsOneWidget);
    expect(find.text('OFFLINE'), findsOneWidget);
    expect(find.text('--'), findsNWidgets(9));
    expect(tester.getSize(find.byType(RpmGauge)).width, greaterThan(300));
    expect(
      tester
          .getSize(
            find.descendant(
              of: find.byType(RpmGauge),
              matching: find.byType(CustomPaint),
            ),
          )
          .width,
      greaterThan(300),
    );
    for (final gauge in [
      find.byType(RpmGauge),
      find.byType(SpeedometerGauge),
    ]) {
      expect(
        find.ancestor(of: gauge, matching: find.byType(GlassPanel)),
        findsNothing,
      );
    }
    expect(
      tester
          .widgetList<GlassPanel>(find.byType(GlassPanel))
          .every((panel) => panel.backgroundColor.alpha == 255),
      isTrue,
    );
    expect(tester.takeException(), isNull);

    expect(find.byTooltip('Bluetooth connection'), findsOneWidget);
    expect(find.byTooltip('Dashboard'), findsNothing);
    expect(find.byTooltip('System settings'), findsNothing);
    expect(find.byTooltip('Vehicle information'), findsNothing);
    expect(find.byTooltip('OBD-II connection'), findsNothing);

    await tester.tap(find.byTooltip('Bluetooth connection'));
    await tester.pumpAndSettle();
    expect(find.text('Bluetooth OBD-II'), findsOneWidget);
    expect(find.text('PAIRED DEVICES'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Back to dashboard'));
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    await tester.pumpAndSettle();
    expect(find.text('KM/H'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.binding.setSurfaceSize(const Size(915, 412));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.binding.setSurfaceSize(const Size(915, 390));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
