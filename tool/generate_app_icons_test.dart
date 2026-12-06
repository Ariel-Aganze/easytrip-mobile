// Renders the launcher icons and native splash images from the in-app brand
// mark (AppLogo + the Material bus glyph), so they always match the app.
//
//   flutter test tool/generate_app_icons_test.dart
//
// Lives outside test/ so CI never runs it. Re-run after changing the logo or
// AppColors.primary, then commit the generated PNGs.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:easytrip/core/theme/app_colors.dart';

const _brand = AppColors.primary;
const _bus = Icons.directions_bus_rounded;

/// A square image of [px] pixels.
enum _Kind {
  legacyAndroid, // rounded green tile on transparent (Android < 8)
  adaptiveForeground, // white bus in the 66/108 safe zone (Android 8+)
  iosIcon, // full-bleed green square, no alpha (iOS masks the corners)
  splash, // white rounded tile with a green bus (matches SplashPage)
}

Widget _art(_Kind kind, double px) {
  Widget tile(double size, Color bg, Color fg, {double radius = 0.28}) =>
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            color: bg, borderRadius: BorderRadius.circular(size * radius)),
        alignment: Alignment.center,
        child: Icon(_bus, color: fg, size: size * 0.56),
      );
  return switch (kind) {
    _Kind.legacyAndroid => Center(child: tile(px * 0.92, _brand, Colors.white)),
    _Kind.adaptiveForeground =>
      Center(child: Icon(_bus, color: Colors.white, size: px * 0.46)),
    // Full bleed; a slightly larger glyph reads better without a tile edge.
    _Kind.iosIcon => Container(
        color: _brand,
        alignment: Alignment.center,
        child: Icon(_bus, color: Colors.white, size: px * 0.6),
      ),
    _Kind.splash => Center(child: tile(px, Colors.white, _brand)),
  };
}

Future<void> _render(WidgetTester tester, _Kind kind, int px, String path,
    {bool opaque = false}) async {
  final key = GlobalKey();
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(px.toDouble(), px.toDouble());
  await tester.pumpWidget(Directionality(
    textDirection: TextDirection.ltr,
    child: RepaintBoundary(
      key: key,
      child: SizedBox(
          width: px.toDouble(),
          height: px.toDouble(),
          child: _art(kind, px.toDouble())),
    ),
  ));
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage();
    final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return raw!.buffer.asUint8List();
  });
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(_png(bytes!, px, px, alpha: !opaque));
}

/// Minimal PNG encoder (RGBA, or RGB when [alpha] is false: the App Store
/// rejects icons with an alpha channel).
Uint8List _png(Uint8List rgba, int w, int h, {required bool alpha}) {
  final bpp = alpha ? 4 : 3;
  final raw = BytesBuilder();
  for (var y = 0; y < h; y++) {
    raw.addByte(0); // filter: none
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      raw.add(rgba.sublist(i, i + bpp));
    }
  }
  Uint8List chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    final len = ByteData(4)..setUint32(0, data.length);
    final crc = ByteData(4)..setUint32(0, _crc32(body));
    return Uint8List.fromList(
        [...len.buffer.asUint8List(), ...body, ...crc.buffer.asUint8List()]);
  }

  final ihdr = ByteData(13)
    ..setUint32(0, w)
    ..setUint32(4, h)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, alpha ? 6 : 2); // RGBA : RGB
  return Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
    ...chunk('IHDR', ihdr.buffer.asUint8List()),
    ...chunk('IDAT', ZLibCodec(level: 9).encode(raw.takeBytes())),
    ...chunk('IEND', const []),
  ]);
}

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

void main() {
  testWidgets('generate launcher icons and splash images', (tester) async {
    final flutterRoot = Platform.environment['FLUTTER_ROOT']!;
    final font = File(
        '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    await tester.runAsync(() async {
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
      await loader.load();
    });

    const res = 'android/app/src/main/res';
    const densities = {
      'mdpi': 1.0,
      'hdpi': 1.5,
      'xhdpi': 2.0,
      'xxhdpi': 3.0,
      'xxxhdpi': 4.0
    };
    for (final MapEntry(key: d, value: s) in densities.entries) {
      await _render(tester, _Kind.legacyAndroid, (48 * s).round(),
          '$res/mipmap-$d/ic_launcher.png');
      await _render(tester, _Kind.adaptiveForeground, (108 * s).round(),
          '$res/drawable-$d/ic_launcher_foreground.png');
      await _render(tester, _Kind.splash, (96 * s).round(),
          '$res/drawable-$d/splash_logo.png');
    }

    const ios = 'ios/Runner/Assets.xcassets';
    final contents = jsonDecode(
            File('$ios/AppIcon.appiconset/Contents.json').readAsStringSync())
        as Map<String, dynamic>;
    for (final img in (contents['images'] as List).cast<Map>()) {
      final file = img['filename'] as String?;
      if (file == null) continue;
      final pt = double.parse((img['size'] as String).split('x').first);
      final scale = double.parse((img['scale'] as String).replaceAll('x', ''));
      await _render(tester, _Kind.iosIcon, (pt * scale).round(),
          '$ios/AppIcon.appiconset/$file',
          opaque: true);
    }
    for (final (suffix, scale) in [('', 1), ('@2x', 2), ('@3x', 3)]) {
      await _render(tester, _Kind.splash, 96 * scale,
          '$ios/LaunchImage.imageset/LaunchImage$suffix.png');
    }
  });
}
