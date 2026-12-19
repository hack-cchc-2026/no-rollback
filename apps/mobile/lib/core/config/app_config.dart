import 'package:flutter_riverpod/flutter_riverpod.dart';

enum DataSourceMode { mock, remote }

/// Single place that decides where data comes from. Screens depend on
/// repository interfaces; only the provider wiring reads this value.
class AppConfig {
  const AppConfig({
    this.dataSource = DataSourceMode.mock,
    this.apiBaseUrl = 'http://localhost:8000',
    this.streamUrl,
    this.kitId = 'OV-KIT-001',
    this.analyticsProject,
  });

  factory AppConfig.fromEnvironment() {
    const source = String.fromEnvironment('DATA_SOURCE', defaultValue: 'mock');
    const api = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://localhost:8000',
    );
    const stream = String.fromEnvironment('STREAM_URL');
    const kit = String.fromEnvironment('KIT_ID', defaultValue: 'OV-KIT-001');
    const project = String.fromEnvironment('ANALYTICS_PROJECT');
    return AppConfig(
      dataSource: source == 'remote'
          ? DataSourceMode.remote
          : DataSourceMode.mock,
      apiBaseUrl: api,
      streamUrl: stream.isEmpty ? null : stream,
      kitId: kit,
      analyticsProject: project.isEmpty ? null : project,
    );
  }

  final DataSourceMode dataSource;
  final String apiBaseUrl;

  /// MJPEG URL of the Vision Worker. When null the simulated source is used.
  final String? streamUrl;

  /// Kit code the backend knows. Replaced by the scanned QR once it exists.
  final String kitId;

  /// Exact project name the server reports on, when it differs from the
  /// active project of the app (the demo data of the server, for instance).
  final String? analyticsProject;

  bool get isMock => dataSource == DataSourceMode.mock;

  AppConfig copyWith({
    DataSourceMode? dataSource,
    String? apiBaseUrl,
    String? streamUrl,
    String? kitId,
    String? analyticsProject,
  }) {
    return AppConfig(
      dataSource: dataSource ?? this.dataSource,
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      streamUrl: streamUrl ?? this.streamUrl,
      kitId: kitId ?? this.kitId,
      analyticsProject: analyticsProject ?? this.analyticsProject,
    );
  }
}

final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);
