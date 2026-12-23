// A navigator list shows the row you are on, and otherwise stays put.
//
// Both halves matter. A list that never went to the row is what was reported;
// one that went to it at every chance would drag back somebody reading
// further down.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:openote/ui/keep_in_sight.dart';

void main() {
  const tall = 30.0;

  /// A hundred rows of 30 points in a list 300 high, unless told otherwise.
  Future<void> show(WidgetTester t, String? row,
      {double height = 300, bool visible = true, int above = 0}) async {
    await t.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 200,
          height: height,
          child: Visibility(
            visible: visible,
            maintainState: true,
            child: KeepInSight(
              row: row,
              builder: (list, reach) => ListView(
                controller: list,
                scrollCacheExtent: reach,
                children: [
                  for (var i = 0; i < above; i++)
                    SizedBox(height: tall, child: Text('above $i')),
                  for (var i = 0; i < 100; i++)
                    KeepInSightRow(
                      active: row == 'r$i',
                      child: SizedBox(height: tall, child: Text('r$i')),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
  }

  ScrollPosition list(WidgetTester t) => t
      .state<ScrollableState>(find.byType(Scrollable, skipOffstage: false))
      .position;

  testWidgets('a row far down is in the middle from the start', (t) async {
    await show(t, 'r80');
    expect(list(t).pixels, 80 * tall - (300 - tall) / 2);
    expect(find.text('r20'), findsNothing,
        reason: 'only the rows near what it shows are kept');
  });

  testWidgets('the last row is at the end', (t) async {
    await show(t, 'r99');
    expect(list(t).pixels, list(t).maxScrollExtent);
  });

  testWidgets('picking a row that can be seen moves nothing', (t) async {
    await show(t, 'r0');
    await show(t, 'r7');
    expect(list(t).pixels, 0);
  });

  testWidgets('a row cut off by the edge is brought in from it', (t) async {
    await show(t, 'r0', height: 310);
    await show(t, 'r10', height: 310);
    expect(list(t).pixels, 11 * tall - 310);
  });

  testWidgets('scrolling away is left alone', (t) async {
    await show(t, 'r0');
    await t.drag(find.byType(ListView), const Offset(0, -900));
    await t.pumpAndSettle();
    final away = list(t).pixels;
    expect(away, greaterThan(300));

    await show(t, 'r0');
    expect(list(t).pixels, away, reason: 'a rebuild is not a reason');
    await show(t, 'r0', above: 5);
    expect(list(t).pixels, away, reason: 'nor are more rows');
    await show(t, 'r0', above: 5, height: 200);
    expect(list(t).pixels, away, reason: 'nor is a shorter list');
  });

  testWidgets('rows appearing above do not move what is being read', (t) async {
    await show(t, 'r5');
    await show(t, 'r5', above: 20);
    expect(list(t).pixels, 0);
  });

  testWidgets('a shorter list keeps the row it was showing', (t) async {
    await show(t, 'r0');
    await show(t, 'r9');
    expect(list(t).pixels, 0);
    await show(t, 'r9', height: 285);
    expect(list(t).pixels, 10 * tall - 285);
  });

  testWidgets('hidden and shown again, it is where it was', (t) async {
    // The end of the list, where a taller window pushes it back.
    await show(t, 'r95');
    final before = list(t).pixels;
    expect(before, list(t).maxScrollExtent);

    await show(t, 'r95', visible: false);
    await show(t, 'r95', visible: false, height: 600);
    expect(list(t).maxScrollExtent, lessThan(before));
    // Shown first and made smaller after, as a window leaving full screen is.
    await show(t, 'r95', height: 600);
    await show(t, 'r95');
    expect(list(t).pixels, before);
  });

  testWidgets('hidden and shown again, the row is in sight', (t) async {
    await show(t, 'r80');
    list(t).jumpTo(0);
    await t.pumpAndSettle();
    expect(find.text('r80'), findsNothing);

    await show(t, 'r80', visible: false);
    await show(t, 'r80');
    expect(list(t).pixels, 80 * tall - (300 - tall) / 2);
  });

  testWidgets('a row picked while it is hidden is there on return', (t) async {
    await show(t, 'r0');
    await show(t, 'r0', visible: false);
    await show(t, 'r50', visible: false);
    await show(t, 'r50');
    expect(list(t).pixels, 50 * tall - (300 - tall) / 2);
  });

  testWidgets('a row that is not in the list moves nothing', (t) async {
    await show(t, 'r0');
    await show(t, 'folded away');
    expect(list(t).pixels, 0);
    await show(t, null);
    expect(list(t).pixels, 0);
    expect(find.text('r80'), findsNothing);
  });
}
