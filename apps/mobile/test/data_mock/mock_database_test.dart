import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/core/persistence/json_store.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';

final _now = DateTime(2026, 12, 18, 11);

void main() {
  test('seeds on first open and persists on every mutation', () async {
    final store = MemoryJsonStore();
    final first = await MockDatabase.open(store, now: () => _now);
    expect(first.data.incidents, isNotEmpty);

    await first.mutate((data) {
      data.incidents[0] = data.incidents[0].resolve(_now, note: 'Cerrado');
    });

    final second = await MockDatabase.open(store, now: () => _now);
    expect(second.data.incidents[0].status, IncidentStatus.resolved);
    expect(second.data.incidents[0].resolutionNote, 'Cerrado');
  });

  test('nextId continues the sequence and survives reopening', () async {
    final store = MemoryJsonStore();
    final first = await MockDatabase.open(store, now: () => _now);
    expect(first.nextId('INS'), 'INS-0044');
    await first.mutate((_) {});
    final second = await MockDatabase.open(store, now: () => _now);
    expect(second.nextId('INS'), 'INS-0045');
  });

  test('reset restores the seed', () async {
    final database = await MockDatabase.open(
      MemoryJsonStore(),
      now: () => _now,
    );
    await database.mutate((data) => data.incidents.clear());
    expect(database.data.incidents, isEmpty);
    await database.reset();
    expect(database.data.incidents, hasLength(5));
    expect(database.nextId('INC'), 'INC-0106');
  });

  test(
    'stale seed version or corrupt data is replaced by a fresh seed',
    () async {
      final store = MemoryJsonStore();
      await store.write('mock_db', {
        'seedVersion': 0,
        'data': <String, dynamic>{},
      });
      expect(
        (await MockDatabase.open(store, now: () => _now)).data.projects,
        isNotEmpty,
      );

      await store.write('mock_db', {
        'seedVersion': MockDatabase.seedVersion,
        'data': {'broken': true},
      });
      expect(
        (await MockDatabase.open(store, now: () => _now)).data.projects,
        isNotEmpty,
      );
    },
  );

  group('FileJsonStore', () {
    late Directory directory;
    setUp(() => directory = Directory.systemTemp.createTempSync('obra_store'));
    tearDown(() => directory.deleteSync(recursive: true));

    test('writes, reads and deletes documents', () async {
      final store = FileJsonStore(Directory('${directory.path}/nested'));
      expect(await store.read('a'), isNull);
      await store.write('a', {'x': 1});
      expect(await store.read('a'), {'x': 1});
      await store.write('a', {'x': 2});
      expect(await store.read('a'), {'x': 2});
      await store.delete('a');
      expect(await store.read('a'), isNull);
    });

    test('a corrupt file reads as missing', () async {
      File('${directory.path}/bad.json').writeAsStringSync('{not json');
      expect(await FileJsonStore(directory).read('bad'), isNull);
    });

    test('database survives a reopen on disk', () async {
      final store = FileJsonStore(directory);
      final first = await MockDatabase.open(store, now: () => _now);
      await first.mutate((d) => d.observations.clear());
      final second = await MockDatabase.open(store, now: () => _now);
      expect(second.data.observations, isEmpty);
    });
  });

  test(
    'live mode drops the demo activity and keeps its own document',
    () async {
      final store = MemoryJsonStore();
      final live = await MockDatabase.open(
        store,
        now: () => _now,
        withActivity: false,
      );
      expect(live.data.inspections, isEmpty);
      expect(live.data.incidents, isEmpty);
      expect(live.data.reports, isEmpty);
      expect(live.data.projects, isNotEmpty);

      final demo = await MockDatabase.open(store, now: () => _now);
      expect(demo.data.inspections, isNotEmpty);

      await live.reset();
      expect(live.data.inspections, isEmpty);
    },
  );
}
