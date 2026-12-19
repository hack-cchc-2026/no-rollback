import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/widgets/evidence_image.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/screens/photo_viewer_screen.dart';

/// Horizontal list of the evidence of an inspection.
class EvidenceStrip extends StatelessWidget {
  const EvidenceStrip({required this.items, super.key});

  final List<Evidence> items;

  static const double _size = 88;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _size,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) => _Thumb(
          evidence: items[index],
          onOpenPhoto: () => PhotoViewerScreen.open(
            context,
            [
              for (final e in items)
                if (e.kind == EvidenceKind.photo) e,
            ],
            items
                .where((e) => e.kind == EvidenceKind.photo)
                .toList()
                .indexOf(items[index]),
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.evidence, required this.onOpenPhoto});

  final Evidence evidence;
  final VoidCallback onOpenPhoto;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPhoto = evidence.kind == EvidenceKind.photo;
    return Semantics(
      label: switch (evidence.kind) {
        EvidenceKind.photo => 'Foto de evidencia',
        EvidenceKind.video =>
          'Reproducir video de evidencia'
              '${evidence.unprotectedFaces ? ', sin protección de rostros' : ''}',
        EvidenceKind.audio => 'Audio de evidencia',
      },
      button: evidence.kind != EvidenceKind.audio,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.button),
        child: GestureDetector(
          onTap: switch (evidence.kind) {
            EvidenceKind.video => () => context.push(
              AppRoutes.videoPlayer,
              extra: evidence,
            ),
            EvidenceKind.photo => onOpenPhoto,
            EvidenceKind.audio => null,
          },
          child: SizedBox(
            width: EvidenceStrip._size,
            height: EvidenceStrip._size,
            child: isPhoto
                ? EvidenceImage(evidence: evidence)
                : ColoredBox(
                    color: scheme.surfaceContainerHigh,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          evidence.kind == EvidenceKind.video
                              ? LucideIcons.video
                              : LucideIcons.mic,
                          color: scheme.onSurfaceVariant,
                        ),
                        if (evidence.unprotectedFaces)
                          Padding(
                            padding: const EdgeInsets.all(AppSpacing.xs),
                            child: Text(
                              'Sin protección de rostros',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
