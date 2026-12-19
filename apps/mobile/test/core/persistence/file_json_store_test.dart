import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/core/persistence/json_store.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('store'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('writes started together all succeed and the last one wins', () async {
    final store = FileJsonStore(dir);
    await Future.wait([
      for (var i = 0; i < 20; i++) store.write('db', {'n': i}),
    ]);
    expect((await store.read('db'))!['n'], 19);
    expect(File('${dir.path}/db.json.tmp').existsSync(), isFalse);
  });

  test('a failed write does not block the next one', () async {
    final store = FileJsonStore(dir);
    await expectLater(store.write('db', {'x': Object()}), throwsA(anything));
    await store.write('db', {'ok': true});
    expect((await store.read('db'))!['ok'], isTrue);
  });
}
