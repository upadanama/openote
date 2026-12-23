// The pen and the eraser are picked up as they were put down.
//
// Reported: every launch went back to the first colour and to the area eraser.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:openote/state/app_state.dart';
import 'package:openote/store/repository.dart';

import 'support/sqlite.dart';

void main() {
  // `init` waits for the first frame before it watches for other devices.
  TestWidgetsFlutterBinding.ensureInitialized();
  var haveSqlite = false;
  setUpAll(() => haveSqlite = initSqliteForTests());

  Future<Repository> open(Directory dir) async {
    final repo = await Repository.openAt(dir);
    addTearDown(repo.dispose);
    return repo;
  }

  Directory folder() {
    final dir = Directory.systemTemp.createTempSync('onote_pen_kept_');
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });
    return dir;
  }

  Future<AppState> launch(Repository repo) async {
    final app = AppState(repo);
    addTearDown(app.dispose);
    await app.init();
    addTearDown(app.cancelPendingSave);
    return app;
  }

  test('colours, thickness and the eraser survive a restart', () async {
    if (!haveSqlite) return markTestSkipped('sqlite unavailable');
    final repo = await open(folder());
    final app = AppState(repo);
    addTearDown(app.dispose);
    app.tool = Tool.pen;
    app.setInkColor('#C63838');
    app.tool = Tool.highlighter;
    app.setInkColor('#A8CCF0');
    app.penSize = 5;
    app.setEraserMode(EraserMode.stroke);

    final again = await launch(repo);
    expect(again.penInk, '#C63838');
    expect(again.highlighterInk, '#A8CCF0');
    expect(again.penSize, 5);
    expect(again.eraserMode, EraserMode.stroke);
    expect(again.tool, Tool.select,
        reason: 'the settings are kept, not the tool in hand');

    again.tool = Tool.pen;
    again.setInkColor('auto');
    again.setEraserMode(EraserMode.area);
    final third = await launch(repo);
    expect(third.penInk, 'auto', reason: 'the automatic ink is a choice too');
    expect(third.eraserMode, EraserMode.area);
  });

  test('a first launch, and values that make no sense, get the defaults',
      () async {
    if (!haveSqlite) return markTestSkipped('sqlite unavailable');
    final repo = await open(folder());
    void isDefault(AppState app) {
      expect(app.penInk, 'auto');
      expect(app.highlighterInk, '#F7E27A');
      expect(app.penSize, 2.5);
      expect(app.eraserMode, EraserMode.area);
    }

    isDefault(await launch(repo));
    repo
      ..setSetting('penInk', 'red')
      ..setSetting('highlighterInk', 7)
      ..setSetting('penSize', -3)
      ..setSetting('eraserMode', 'everything');
    isDefault(await launch(repo));
  });
}
