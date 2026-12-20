import 'package:obravision_mobile/core/persistence/json_store.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_data.dart';
import 'package:obravision_mobile/data_mock/mock_seed.dart';

/// Simulated backend state, loaded from local storage or seeded the first
/// time. Every change is written back so it survives restarts.
///
/// With `withActivity: false` (data comes from the API) the activity seed is
/// dropped and a separate document is used, so demo inspections never mix
/// with real ones. The profile, projects and kit stay, because they have no
/// endpoint yet.
class MockDatabase {
  MockDatabase._(this.store, this._now, this.data, this._document);

  static const _demoDocument = 'mock_db';
  static const _liveDocument = 'local_db';

  /// Bump when the seed changes shape so stale saved data is replaced.
  static const seedVersion = 1;

  final JsonStore store;
  final Clock _now;
  final String _document;
  MockData data;

  static Future<MockDatabase> open(
    JsonStore store, {
    Clock? now,
    bool withActivity = true,
  }) async {
    final clock = now ?? DateTime.now;
    final document = withActivity ? _demoDocument : _liveDocument;
    final saved = await store.read(document);
    if (saved != null && saved['seedVersion'] == seedVersion) {
      try {
        final data = MockData.fromJson(saved['data'] as Map<String, dynamic>);
        return MockDatabase._(store, clock, data, document);
      } on Object {
        // Unreadable saved data falls through to a fresh seed.
      }
    }
    final database = MockDatabase._(
      store,
      clock,
      _seed(clock(), withActivity),
      document,
    );
    await database._persist();
    return database;
  }

  static MockData _seed(DateTime now, bool withActivity) {
    final data = MockSeed.build(now);
    if (!withActivity) {
      data.inspections.clear();
      data.incidents.clear();
      data.evidence.clear();
      data.observations.clear();
      data.actions.clear();
      data.reports.clear();
    }
    return data;
  }

  Future<void> mutate(void Function(MockData data) change) async {
    change(data);
    await _persist();
  }

  /// Replaces every entity with the seed. Preferences are kept.
  Future<void> reset() async {
    data = _seed(_now(), _document == _demoDocument);
    await _persist();
  }

  String nextId(String prefix) {
    final next = (data.counters[prefix] ?? 0) + 1;
    data.counters[prefix] = next;
    return '$prefix-${next.toString().padLeft(4, '0')}';
  }

  Future<void> _persist() => store.write(_document, {
    'seedVersion': seedVersion,
    'data': data.toJson(),
  });
}
