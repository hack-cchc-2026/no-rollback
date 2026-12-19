import 'dart:io';

import 'package:flutter/services.dart';

/// Widget tests render with a placeholder font whose glyphs are far wider than
/// real text, which causes false overflows. Load the bundled fonts instead.
Future<void> loadAppFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final file in files) {
      final bytes = await File('assets/fonts/$file').readAsBytes();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  await load('Manrope', ['Manrope-Variable.ttf']);
  await load('IBM Plex Mono', [
    'IBMPlexMono-Medium.ttf',
    'IBMPlexMono-SemiBold.ttf',
  ]);
}
