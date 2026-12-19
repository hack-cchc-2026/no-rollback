import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/widgets/evidence_image.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';

/// Full-screen photos: swipe to change photo, pinch or double tap to zoom.
class PhotoViewerScreen extends StatefulWidget {
  const PhotoViewerScreen({
    required this.photos,
    this.initialIndex = 0,
    super.key,
  });

  final List<Evidence> photos;
  final int initialIndex;

  /// Opens the viewer over the current screen.
  static Future<void> open(
    BuildContext context,
    List<Evidence> photos,
    int index,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PhotoViewerScreen(photos: photos, initialIndex: index),
    ),
  );

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late final PageController _pages = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.photos.length;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(total > 1 ? 'Foto ${_index + 1} de $total' : 'Foto'),
      ),
      body: PageView.builder(
        controller: _pages,
        itemCount: total,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) => InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: EvidenceImage(
              evidence: widget.photos[i],
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}
