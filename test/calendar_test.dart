import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_horarios/screens/month_calendar_grid.dart';

void main() {
  for (final width in [320.0, 400.0]) {
    testWidgets(
        'weekday headers align with cells without a vertical gap at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
              data: const MediaQueryData(
                  padding: EdgeInsets.only(top: 32, bottom: 24)),
              child: Scaffold(
                  body: MonthCalendarGrid(
                      cells: List.generate(35,
                          (index) => Center(child: Text('${index + 1}'))))))));
      for (var col = 0; col < 7; col++) {
        final label =
            find.byKey(ValueKey('weekday-${MonthCalendarGrid.weekdays[col]}'));
        final cell = find.byKey(ValueKey('calendar-cell-$col'));
        expect(
            tester.getCenter(label).dx, closeTo(tester.getCenter(cell).dx, .1));
        expect(tester.getTopLeft(cell).dy, 30);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
