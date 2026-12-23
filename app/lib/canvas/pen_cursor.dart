import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/onote_theme.dart' show OnoteColors;

/// The pointer while a pen or a highlighter is in hand: a pen, whose tip is
/// the point that draws.
///
/// **A real system cursor, not a picture on the page.** A picture is painted a
/// frame behind the hand, so the tip would trail the ink it is making. Windows
/// moves its own cursor, and the engine there takes one from the app
/// (`createCustomCursor/windows`). No other engine does, so everywhere else
/// [of] answers with the cross.
@immutable
class PenCursor extends MouseCursor {
  const PenCursor._(this.scale);

  /// The pen for the screen [context] is on, or the cross where the app cannot
  /// give the system a cursor.
  static MouseCursor of(BuildContext context) =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
          ? PenCursor._(MediaQuery.devicePixelRatioOf(context))
          : SystemMouseCursors.precise;

  /// Screen pixels to a point. The system draws a cursor pixel for pixel, so
  /// one made for another screen comes out the wrong size.
  final double scale;

  /// The picture's width and height, in points.
  static const double side = 28;

  /// Where the tip is in the picture, in points. The outline needs the margin.
  static const Offset tip = Offset(2, 26);

  /// The name the engine knows each size by, or null if it would not take it.
  static final Map<double, Future<String?>> _names = {};

  Future<String?> _name() => _names[scale] ??= _make();

  Future<String?> _make() async {
    final px = (side * scale).round();
    final recorder = ui.PictureRecorder();
    _paint(Canvas(recorder)..scale(px / side));
    final picture = recorder.endRecording();
    final image = await picture.toImage(px, px);
    picture.dispose();
    final data =
        await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    image.dispose();
    if (data == null) return null;
    // Windows wants blue first.
    final bytes = Uint8List(px * px * 4);
    for (var i = 0; i < bytes.length; i += 4) {
      bytes[i] = data.getUint8(i + 2);
      bytes[i + 1] = data.getUint8(i + 1);
      bytes[i + 2] = data.getUint8(i);
      bytes[i + 3] = data.getUint8(i + 3);
    }
    try {
      return await SystemChannels.mouseCursor
          .invokeMethod<String>('createCustomCursor/windows', {
        'name': 'openote-pen-$px',
        'buffer': bytes,
        'width': px,
        'height': px,
        // Doubles: the engine reads them as doubles and nothing else.
        'hotX': (tip.dx * scale).roundToDouble(),
        'hotY': (tip.dy * scale).roundToDouble(),
      });
    } on PlatformException {
      return null;
    }
  }

  /// Draws the pen, its tip at [tip], leaning the way a right hand holds it.
  ///
  /// The colours are the brand's and do not follow the theme: the same cursor
  /// crosses white handouts and dark pages, and the white edge is what keeps
  /// it visible on both.
  static void _paint(Canvas canvas) {
    canvas
      ..save()
      ..translate(tip.dx, tip.dy)
      ..rotate(-math.pi / 4);
    const half = 3.4;
    final nib = Path()
      ..moveTo(0, 0)
      ..lineTo(8, -half)
      ..lineTo(8, half)
      ..close();
    const collar = Rect.fromLTRB(8, -half, 10.5, half);
    final barrel = RRect.fromLTRBAndCorners(10.5, -half, 28.5, half,
        topRight: const Radius.circular(2.4),
        bottomRight: const Radius.circular(2.4));
    final edge = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2.4;
    canvas
      ..drawPath(nib, edge)
      ..drawRect(collar, edge)
      ..drawRRect(barrel, edge)
      ..drawRRect(barrel, Paint()..color = OnoteColors.ink600)
      ..drawRect(collar, Paint()..color = OnoteColors.brass400)
      ..drawPath(nib, Paint()..color = OnoteColors.ink900)
      ..restore();
  }

  @override
  MouseCursorSession createSession(int device) =>
      _PenCursorSession(this, device);

  @override
  String get debugDescription => 'pen';

  @override
  bool operator ==(Object other) => other is PenCursor && other.scale == scale;

  @override
  int get hashCode => scale.hashCode;
}

class _PenCursorSession extends MouseCursorSession {
  _PenCursorSession(PenCursor super.cursor, super.device);

  /// The first pen takes a moment to make, and the pointer can be over
  /// something else by then.
  bool _over = false;

  @override
  Future<void> activate() async {
    final name = await (cursor as PenCursor)._name();
    if (_over) return;
    if (name != null) {
      try {
        await SystemChannels.mouseCursor
            .invokeMethod<void>('setCustomCursor/windows', {'name': name});
        return;
      } on PlatformException {
        // The cross below, rather than whatever pointer was there before.
      }
    }
    if (_over) return;
    await SystemChannels.mouseCursor.invokeMethod<void>('activateSystemCursor',
        {'device': device, 'kind': SystemMouseCursors.precise.kind});
  }

  @override
  void dispose() => _over = true;
}
