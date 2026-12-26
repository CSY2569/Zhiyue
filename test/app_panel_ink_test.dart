import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/widgets/app_panel.dart';

void main() {
  testWidgets('AppPanel provides an ink surface for tappable children', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppPanel(
            child: ListTile(title: const Text('可点击行'), onTap: () => taps++),
          ),
        ),
      ),
    );
    await tester.pump();

    // The panel itself supplies the Material; the tappable ListTile must not
    // trigger Flutter's "No Material widget found" ink assertion.
    final material = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(AppPanel),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(material.type, MaterialType.transparency);

    await tester.tap(find.text('可点击行'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
}
