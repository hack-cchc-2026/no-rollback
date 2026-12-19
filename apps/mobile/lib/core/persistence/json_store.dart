import 'dart:convert';
import 'dart:io';

/// Named JSON documents. Implementations decide where they live.
abstract interface class JsonStore {
  Future<Map<String, dynamic>?> read(String name);
  Future<void> write(String name, Map<String, dynamic> data);
  Future<void> delete(String name);
}

class MemoryJsonStore implements JsonStore {
  final Map<String, String> _documents = {};

  @override
  Future<Map<String, dynamic>?> read(String name) async {
    final text = _documents[name];
    return text == null ? null : jsonDecode(text) as Map<String, dynamic>;
  }

  @override
  Future<void> write(String name, Map<String, dynamic> data) async {
    _documents[name] = jsonEncode(data);
  }

  @override
  Future<void> delete(String name) async => _documents.remove(name);
}

/// Stores each document as `<root>/<name>.json`. Writes go through a temporary
/// file so a crash cannot leave a half-written document.
class FileJsonStore implements JsonStore {
  FileJsonStore(this.root);

  final Directory root;

  File _file(String name) => File('${root.path}/$name.json');

  @override
  Future<Map<String, dynamic>?> read(String name) async {
    final file = _file(name);
    if (!await file.exists()) return null;
    try {
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } on FormatException {
      return null;
    }
  }

  /// Writes run one after another: they share one temporary file per
  /// document, so two at once made the second rename fail.
  Future<void> _queue = Future.value();

  @override
  Future<void> write(String name, Map<String, dynamic> data) {
    final run = _queue.then((_) => _write(name, data));
    _queue = run.then((_) {}, onError: (Object _) {});
    return run;
  }

  Future<void> _write(String name, Map<String, dynamic> data) async {
    await root.create(recursive: true);
    final temp = File('${_file(name).path}.tmp');
    await temp.writeAsString(jsonEncode(data), flush: true);
    await temp.rename(_file(name).path);
  }

  @override
  Future<void> delete(String name) async {
    final file = _file(name);
    if (await file.exists()) await file.delete();
  }
}
