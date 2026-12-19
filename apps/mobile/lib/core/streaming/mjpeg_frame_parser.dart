import 'dart:typed_data';

/// Extracts JPEG frames from a multipart MJPEG byte stream by looking for the
/// start (FFD8) and end (FFD9) markers, ignoring the multipart headers.
class MjpegFrameParser {
  MjpegFrameParser({this.maxFrameBytes = 4 * 1024 * 1024});

  /// A frame larger than this is treated as corruption and dropped.
  final int maxFrameBytes;

  final List<int> _buffer = [];

  List<Uint8List> add(List<int> chunk) {
    _buffer.addAll(chunk);
    final frames = <Uint8List>[];
    while (true) {
      final start = _indexOf(0xD8, 0);
      if (start < 0) {
        // Keep the last byte: it may be the 0xFF of a marker split in two.
        if (_buffer.length > 1) _buffer.removeRange(0, _buffer.length - 1);
        break;
      }
      final end = _indexOf(0xD9, start + 2);
      if (end < 0) {
        if (start > 0) _buffer.removeRange(0, start);
        if (_buffer.length > maxFrameBytes) _buffer.clear();
        break;
      }
      frames.add(Uint8List.fromList(_buffer.sublist(start, end + 2)));
      _buffer.removeRange(0, end + 2);
    }
    return frames;
  }

  void reset() => _buffer.clear();

  /// Position of `0xFF, second` at or after [from], or -1.
  int _indexOf(int second, int from) {
    for (var i = from; i < _buffer.length - 1; i++) {
      if (_buffer[i] == 0xFF && _buffer[i + 1] == second) return i;
    }
    return -1;
  }
}
