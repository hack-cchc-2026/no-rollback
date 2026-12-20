import 'dart:io';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';

/// Photo evidence from the bundled assets (seed) or from a local file.
class EvidenceImage extends StatelessWidget {
  const EvidenceImage({
    required this.evidence,
    this.fit = BoxFit.cover,
    super.key,
  });

  final Evidence evidence;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget broken(BuildContext context, Object error, StackTrace? stack) =>
        ColoredBox(
          color: scheme.surfaceContainerHigh,
          child: Center(
            child: Icon(LucideIcons.imageOff, color: scheme.onSurfaceVariant),
          ),
        );

    return switch (evidence.storage) {
      EvidenceStorage.asset => Image.asset(
        evidence.path,
        fit: fit,
        errorBuilder: broken,
      ),
      EvidenceStorage.file => Image.file(
        File(evidence.path),
        fit: fit,
        errorBuilder: broken,
      ),
      EvidenceStorage.network => Image.network(
        evidence.path,
        fit: fit,
        errorBuilder: broken,
      ),
    };
  }
}
