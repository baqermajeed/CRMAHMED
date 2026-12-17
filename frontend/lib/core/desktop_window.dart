import 'dart:io' show Platform;
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:window_manager/window_manager.dart';

/// Opens Windows app maximized with a surface refresh to avoid the
/// grey empty frame / clipped content startup bug on Windows.
Future<void> setupDesktopWindow() async {
  if (kIsWeb || !Platform.isWindows) return;

  await windowManager.ensureInitialized();

  const options = WindowOptions(
    size: Size(1280, 800),
    center: true,
    skipTaskbar: false,
    title: 'نظام ادارة حجوزات عيادة الفيروز',
    titleBarStyle: TitleBarStyle.normal,
  );

  await windowManager.waitUntilReadyToShow(options, () async {
    await windowManager.setResizable(true);
    await windowManager.setMaximizable(true);
    await windowManager.setMinimumSize(const Size(1024, 640));
    await windowManager.show();
    await windowManager.focus();

    // Maximize after the first show so the Flutter HWND gets a real size.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await windowManager.maximize();

    // Nudge size by 1px to force a surface redraw (Windows DPI / maximize bug).
    final size = await windowManager.getSize();
    await windowManager.setSize(Size(size.width + 1, size.height + 1));
    await windowManager.setSize(size);
  });
}
