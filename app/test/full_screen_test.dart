// Full screen gives the page the whole window and keeps the pens in reach.
//
// The page must be the SAME page on both sides of it. A canvas rebuilt from
// nothing would drop the stroke being drawn and anything else it was holding.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:openote/canvas/page_canvas.dart';
import 'package:openote/core/full_screen_window.dart';
import 'package:openote/model/models.dart';
import 'package:openote/state/app_state.dart';
import 'package:openote/store/repository.dart';
import 'package:openote/ui/app_shell.dart';
import 'package:openote/ui/page_corner.dart';
import 'package:openote/ui/sidebar.dart';

import 'support/app.dart';
import 'support/sqlite.dart';

void main() {
  var haveSqlite = false;
  setUpAll(() => haveSqlite = initSqliteForTests());

  late Directory tmp;
  late Repository repo;
  late AppState app;
  late List<Object?> asked;

  final toggle = find.byKey(const ValueKey('full-screen-toggle'));
  final inkBar = find.byKey(const ValueKey('ink-bar'));
  final commandRow = find.byKey(const ValueKey('command-row'));

  /// [inSection] is the extra section to open in, on the last of its pages.
  Future<void> shell(WidgetTester tester,
      {int moreSections = 0, int? inSection}) async {
    AppState.syncLogEnabled = false;
    asked = [];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(FullScreenWindow.channel, (call) async {
      asked.add(call.arguments);
      return null;
    });
    await tester.runAsync(() async {
      tmp = Directory.systemTemp.createTempSync('onote_full_screen_');
      repo = await Repository.openAt(tmp);
      final nb = await repo.createNotebook('Full screen');
      String at(int i) => 'z${'$i'.padLeft(3, '0')}';
      String? open;
      for (var i = 0; i < moreSections; i++) {
        final section = repo.upsertNode(
            nb.id,
            TreeNode(
                kind: NodeKind.section, title: 'Extra $i', position: at(i)));
        if (i != inSection) continue;
        for (var j = 0; j < 40; j++) {
          open = repo
              .upsertNode(
                  nb.id,
                  TreeNode(
                      kind: NodeKind.page,
                      parentId: section.id,
                      title: 'Leaf $j',
                      position: at(j)))
              .id;
        }
      }
      app = AppState(repo)
        ..notebookId = nb.id
        ..spellCheckEnabled = false;
      app.reloadNodes();
      await app.selectPage(
          open ?? app.nodes.firstWhere((n) => n.kind == NodeKind.page).id);
    });
    app.markOnboardingSeen();
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() {
      messenger.setMockMethodCallHandler(FullScreenWindow.channel, null);
      AppState.syncLogEnabled = true;
      app.cancelPendingSave();
      repo.dispose();
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    });
    await tester.pumpWidget(testApp(AppShell(app: app)));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
  }

  testWidgets('the corner button clears the bars away and brings them back',
      (tester) async {
    if (!haveSqlite) return markTestSkipped('sqlite unavailable');
    await shell(tester);
    final canvas = tester.state(find.byType(PageCanvas));
    expect(find.byType(Sidebar), findsOneWidget);
    expect(inkBar, findsNothing);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsNothing);
    expect(commandRow, findsNothing);
    expect(tester.getSize(find.byType(PageCanvas)), const Size(1400, 900));
    expect(tester.state(find.byType(PageCanvas)), same(canvas),
        reason: 'the page is moved, not rebuilt');

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsOneWidget);
    expect(commandRow, findsOneWidget);
    expect(inkBar, findsNothing);
    expect(tester.state(find.byType(PageCanvas)), same(canvas));
    expect(asked, [true, false], reason: 'the window is told both times');
  });

  testWidgets('the section and the page you are on can be seen',
      (tester) async {
    // Reported: with a long notebook, every launch and every way out of full
    // screen left the section being taught from somewhere below the bottom of
    // the list, and it had to be found again.
    if (!haveSqlite) return markTestSkipped('sqlite unavailable');
    await shell(tester, moreSections: 60, inSection: 57);

    Finder row(String title) => find.descendant(
        of: find.byType(Sidebar), matching: find.text(title));
    Finder listOf(String title) =>
        find.ancestor(of: row(title), matching: find.byType(ListView));
    void inSight(String title) {
      expect(row(title), findsOneWidget);
      final list = tester.getRect(listOf(title));
      final at = tester.getRect(row(title));
      expect(at.top >= list.top && at.bottom <= list.bottom, isTrue,
          reason: '$title at $at, in a list at $list');
    }

    ScrollPosition position(String title) => tester
        .state<ScrollableState>(find
            .descendant(
                of: listOf(title), matching: find.byType(Scrollable))
            .first)
        .position;

    // As the app opens.
    inSight('Extra 57');
    inSight('Leaf 39');
    final sections = position('Extra 57');
    final pages = position('Leaf 39');
    final (atSection, atPage) = (sections.pixels, pages.pixels);
    expect(atSection, greaterThan(0));
    expect(atPage, greaterThan(0));

    // Full screen, in a window that grows and shrinks as the real one does.
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsNothing);
    tester.view.physicalSize = const Size(1600, 1300);
    await tester.pumpAndSettle();
    // Something new while it is hidden is there when it comes back.
    repo.upsertNode(
        app.notebookId!,
        TreeNode(
            kind: NodeKind.section, title: 'Made since', position: 'zz'));
    app.reloadNodes();
    app.refresh();
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();
    expect(sections.pixels, atSection);
    expect(pages.pixels, atPage);
    inSight('Extra 57');
    inSight('Leaf 39');
    expect(find.text('Made since'), findsOneWidget);

    // Scrolled away from both: left alone until the sidebar comes back.
    sections.jumpTo(0);
    pages.jumpTo(0);
    app.refresh();
    await tester.pumpAndSettle();
    expect(sections.pixels, 0);
    expect(pages.pixels, 0);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    inSight('Extra 57');
    inSight('Leaf 39');
  });

  testWidgets('the pens can be picked, and put away', (tester) async {
    if (!haveSqlite) return markTestSkipped('sqlite unavailable');
    await shell(tester);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.getRect(inkBar).overlaps(tester.getRect(
            find.byType(PageCorner))),
        isFalse);

    await tester.tap(find.byTooltip('Highlighter (H)'));
    await tester.pumpAndSettle();
    expect(app.tool, Tool.highlighter);
    await tester.tap(find.byTooltip('Pen (P)'));
    await tester.pumpAndSettle();
    expect(app.tool, Tool.pen);

    await tester.tap(find.byKey(const ValueKey('full-screen-pens')));
    await tester.pumpAndSettle();
    expect(inkBar, findsNothing);
    expect(app.tool, Tool.pen, reason: 'hiding the bar keeps the pen in hand');
  });

  testWidgets('F11 goes in and out, and Escape leaves', (tester) async {
    if (!haveSqlite) return markTestSkipped('sqlite unavailable');
    await shell(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pumpAndSettle();
    expect(inkBar, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pumpAndSettle();
    expect(inkBar, findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pumpAndSettle();
    app.setTool(Tool.pen);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(app.tool, Tool.select, reason: 'the first Escape puts the pen down');
    expect(inkBar, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(inkBar, findsNothing);
  });

  testWidgets('the book button opens the pages over the page', (tester) async {
    if (!haveSqlite) return markTestSkipped('sqlite unavailable');
    await shell(tester);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    await tester.tap(find.byKey(const ValueKey('full-screen-pages')));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
  });
}
