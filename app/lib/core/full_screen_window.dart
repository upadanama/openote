import 'package:flutter/services.dart';

/// Asks the runner to give the window the whole monitor, or to put it back.
///
/// Only the Windows runner answers. Anywhere else the shell still clears its
/// own bars away, so full screen fills the window rather than the monitor.
abstract final class FullScreenWindow {
  static const MethodChannel channel = MethodChannel('openote/window');

  static Future<void> set(bool on) async {
    try {
      await channel.invokeMethod<void>('setFullScreen', on);
    } on MissingPluginException {
      // This platform's runner has no full screen of its own.
    }
  }
}
