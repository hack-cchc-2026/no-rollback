import 'package:obravision_mobile/core/persistence/json_store.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_data.dart';
import 'package:obravision_mobile/data_mock/mock_seed.dart';

/// Simulated backend state, loaded from local storage or seeded the first
/// time. Every change is written back so it survives restarts.
class MockDatabase {
  MockDatabase._(this.store, this._now, this.data);

  static const _documentName = 'mock_db';

  /// Bump when the seed changes shape so stale saved data is replaced.
  static const seedVersion = 1;

  final JsonStore store;
  final Clock _now;
  MockData data;

  static Future<MockDatabase> open(JsonStore store, {Clock? now}) async {
    final clock = now ?? DateTime.now;
    final saved = await store.read(_documentName);
    if (saved != null && saved['seedVersion'] == seedVersion) {
      try {
        final data = MockData.fromJson(saved['data'] as Map<String, dynamic>);
        return MockDatabase._(store, clock, data);
      } on Object {
        // Unreadable saved data falls through to a fresh seed.
      }
    }
    final database = MockDatabase._(store, clock, MockSeed.build(clock()));
    await database._persist();
    return database;
  }

  Future<void> mutate(void Function(MockData data) change) async {
    change(data);
    await _persist();
  }

  /// Replaces every entity with the seed. Preferences are kept.
  Future<void> reset() async {
    data = MockSeed.build(_now());
    await _persist();
  }

  String nextId(String prefix) {
    final next = (data.counters[prefix] ?? 0) + 1;
    data.counters[prefix] = next;
    return '$prefix-${next.toString().padLeft(4, '0')}';
  }

  Future<void> _persist() => store.write(_documentName, {
    'seedVersion': seedVersion,
    'data': data.toJson(),
  });
}
