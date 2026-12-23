// With a pen in hand the pointer is a pen, and its tip is where the ink lands.
//
// On Windows it is a system cursor made by the app. The engine reads each
// argument as one exact type and stops the whole app on any other, so the
// types on the wire are part of what is checked here.
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:openote/canvas/page_canvas.dart';
import 'package:openote/canvas/pen_cursor.dart';
import 'package:openote/model/models.dart';
import 'package:openote/state/app_state.dart';
import 'package:openote/store/repository.dart';

import 'support/app.dart';
import 'support/sqlite.dart';

void main() {
  var haveSqlite = false;
  setUpAll(() => haveSqlite = initSqliteForTests());

  final onWindows = TargetPlatformVariant.only(TargetPlatform.windows);

  Future<void> hover(WidgetTester t, Offset at) async {
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: at);
    await t.pump();
  }

  testWidgets('the system is given a pen, with its tip as the point',
      (t) async {
    final calls = <MethodCall>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.mouseCursor, (c) async {
      calls.add(c);
      return c.method == 'createCustomCursor/windows'
          ? (c.arguments as Map)['name']
          : null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.mouseCursor, null));
    t.view.physicalSize = const Size(1000, 750);
    t.view.devicePixelRatio = 1.25;
    addTearDown(t.view.reset);

    await t.pumpWidget(testApp(Builder(
        builder: (context) => MouseRegion(
            cursor: PenCursor.of(context), child: const SizedBox.expand()))));
    await hover(t, const Offset(100, 100));
    MethodCall? call(String method) =>
        calls.where((c) => c.method == method).firstOrNull;
    // The picture is made by the engine, outside the test's own clock.
    for (var i = 0; i < 100 && call('setCustomCursor/windows') == null; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump();
    }

    final made = call('createCustomCursor/windows')!.arguments as Map;
    const px = 35; // 28 points at 1.25
    expect(made['width'], isA<int>());
    expect(made['width'], px);
    expect(made['height'], isA<int>());
    expect(made['height'], px);
    expect(made['hotX'], isA<double>());
    expect(made['hotX'], (PenCursor.tip.dx * 1.25).roundToDouble());
    expect(made['hotY'], isA<double>());
    expect(made['hotY'], (PenCursor.tip.dy * 1.25).roundToDouble());
    expect(made['buffer'], isA<Uint8List>());
    final buffer = made['buffer'] as Uint8List;
    expect(buffer.length, px * px * 4);

    List<int> pixel(int x, int y) =>
        buffer.sublist((y * px + x) * 4, (y * px + x) * 4 + 4);
    expect(pixel(0, 0)[3], 0, reason: 'nothing around the pen');
    // Three points up the nib from the tip: dark blue, and blue comes first.
    final nib = pixel(5, 29);
    expect(nib[3], 255);
    expect(nib[0], greaterThan(nib[2] + 30));

    expect((call('setCustomCursor/windows')!.arguments as Map)['name'],
        made['name']);
    expect(
        calls.where((c) =>
            c.method == 'activateSystemCursor' &&
            (c.arguments as Map)['kind'] == 'precise'),
        isEmpty,
        reason: 'never the cross on the way');
  }, variant: onWindows);

  testWidgets('a system that will not take the pen gets the cross', (t) async {
    final kinds = <Object?>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.mouseCursor, (c) async {
      if (c.method == 'createCustomCursor/windows') {
        throw PlatformException(code: 'Argument error');
      }
      kinds.add((c.arguments as Map)['kind']);
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.mouseCursor, null));
    t.view.physicalSize = const Size(1200, 900);
    t.view.devicePixelRatio = 1.5;
    addTearDown(t.view.reset);

    await t.pumpWidget(testApp(Builder(
        builder: (context) => MouseRegion(
            cursor: PenCursor.of(context), child: const SizedBox.expand()))));
    await hover(t, const Offset(100, 100));
    for (var i = 0; i < 100 && !kinds.contains('precise'); i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump();
    }
    expect(kinds, contains('precise'));
  }, variant: onWindows);

  testWidgets('elsewhere it is the cross', (t) async {
    late MouseCursor cursor;
    await t.pumpWidget(testApp(Builder(builder: (context) {
      cursor = PenCursor.of(context);
      return const SizedBox();
    })));
    expect(cursor, SystemMouseCursors.precise);
  }, variant: const TargetPlatformVariant(
      {TargetPlatform.linux, TargetPlatform.macOS}));

  testWidgets('the page shows it for the pen and the highlighter only',
      (t) async {
    if (!haveSqlite) return markTestSkipped('sqlite unavailable');
    late Directory tmp;
    late Repository repo;
    late AppState app;
    AppState.syncLogEnabled = false;
    await t.runAsync(() async {
      tmp = Directory.systemTemp.createTempSync('onote_pen_cursor_');
      repo = await Repository.openAt(tmp);
      final nb = await repo.createNotebook('Ink');
      app = AppState(repo)..notebookId = nb.id;
      app.reloadNodes();
      await app.selectPage(
          app.nodes.where((n) => n.kind == NodeKind.page).first.id);
    });
    addTearDown(() {
      AppState.syncLogEnabled = true;
      app.cancelPendingSave();
      repo.dispose();
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    });
    await t.pumpWidget(testApp(Scaffold(
      body: SizedBox(
        width: 800,
        height: 600,
        child: ListenableBuilder(
          listenable: app,
          builder: (_, __) => PageCanvas(state: app),
        ),
      ),
    )));
    await t.pump();
    await hover(t, const Offset(400, 400));

    Future<MouseCursor?> cursorWith(Tool tool) async {
      app.setTool(tool);
      await t.pump();
      await t.pump();
      return RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
    }

    expect(await cursorWith(Tool.pen), isA<PenCursor>());
    expect(await cursorWith(Tool.eraser), SystemMouseCursors.cell);
    expect(await cursorWith(Tool.highlighter), isA<PenCursor>());
    expect(await cursorWith(Tool.lasso), SystemMouseCursors.precise);
    app.cancelPendingSave();
  }, variant: onWindows);
}
