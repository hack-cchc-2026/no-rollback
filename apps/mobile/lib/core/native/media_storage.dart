import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Local files of an inspection. Nothing here is uploaded or versioned.
abstract interface class MediaStorage {
  /// Moves a temporary file into `inspections/<id>/media/` and returns the
  /// final path.
  Future<String> adopt(String inspectionId, String tempPath, String fileName);

  /// A path for a file that will be written directly (audio recordings).
  Future<String> newPath(String inspectionId, String fileName);

  Future<void> delete(String path);
}

class LocalMediaStorage implements MediaStorage {
  LocalMediaStorage({Future<Directory> Function()? root})
    : _root = root ?? _defaultRoot;

  final Future<Directory> Function() _root;

  static Future<Directory> _defaultRoot() async {
    final documents = await getApplicationDocumentsDirectory();
    return Directory('${documents.path}/obravision');
  }

  Future<Directory> _mediaDir(String inspectionId) async {
    final root = await _root();
    return Directory('${root.path}/inspections/$inspectionId/media')
        .create(recursive: true);
  }

  @override
  Future<String> newPath(String inspectionId, String fileName) async =>
      '${(await _mediaDir(inspectionId)).path}/$fileName';

  @override
  Future<String> adopt(
    String inspectionId,
    String tempPath,
    String fileName,
  ) async {
    final target = await newPath(inspectionId, fileName);
    final source = File(tempPath);
    try {
      await source.rename(target);
    } on FileSystemException {
      // Rename fails across volumes: copy and remove instead.
      await source.copy(target);
      await source.delete();
    }
    return target;
  }

  @override
  Future<void> delete(String path) async {
    final file = File(path);
    if (file.existsSync()) await file.delete();
  }
}
