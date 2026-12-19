import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/core/config/app_config.dart';

void main() {
  test('defaults to mock data and no stream url', () {
    final config = AppConfig.fromEnvironment();
    expect(config.dataSource, DataSourceMode.mock);
    expect(config.isMock, isTrue);
    expect(config.streamUrl, isNull);
  });

  test('copyWith switches the data source', () {
    final config = const AppConfig().copyWith(
      dataSource: DataSourceMode.remote,
    );
    expect(config.isMock, isFalse);
  });
}
