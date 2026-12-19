import 'package:flutter_riverpod/flutter_riverpod.dart';

enum DataSourceMode { mock, remote }

/// Single place that decides where data comes from. Screens depend on
/// repository interfaces; only the provider wiring reads this value.
class AppConfig {
  const AppConfig({
    this.dataSource = DataSourceMode.mock,
    this.apiBaseUrl = 'http://localhost:8000',
    this.streamUrl,
  });

  factory AppConfig.fromEnvironment() {
    const source = String.fromEnvironment('DATA_SOURCE', defaultValue: 'mock');
    const api = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://localhost:8000',
    );
    const stream = String.fromEnvironment('STREAM_URL');
    return AppConfig(
      dataSource: source == 'remote'
          ? DataSourceMode.remote
          : DataSourceMode.mock,
      apiBaseUrl: api,
      streamUrl: stream.isEmpty ? null : stream,
    );
  }

  final DataSourceMode dataSource;
  final String apiBaseUrl;

  /// MJPEG URL of the Vision Worker. When null the simulated source is used.
  final String? streamUrl;

  bool get isMock => dataSource == DataSourceMode.mock;

  AppConfig copyWith({
    DataSourceMode? dataSource,
    String? apiBaseUrl,
    String? streamUrl,
  }) {
    return AppConfig(
      dataSource: dataSource ?? this.dataSource,
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      streamUrl: streamUrl ?? this.streamUrl,
    );
  }
}

final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);
