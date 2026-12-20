import 'package:obravision_mobile/features/inspection/models/camera_source.dart';

enum ThemePreference { dark, light }

class AppPreferences {
  const AppPreferences({
    this.theme = ThemePreference.dark,
    this.defaultSource = CameraSource.helmet,
    this.detectionOverlay = true,
    this.autoTranscription = true,
    this.criticalAlerts = true,
    this.offlineSync = true,
    this.streamUrl,
    this.serverUrl,
    this.activeProjectId,
  });

  factory AppPreferences.fromJson(Map<String, dynamic> json) => AppPreferences(
    theme: ThemePreference.values.byName(json['theme'] as String? ?? 'dark'),
    defaultSource: CameraSource.values.byName(
      json['defaultSource'] as String? ?? 'helmet',
    ),
    detectionOverlay: json['detectionOverlay'] as bool? ?? true,
    autoTranscription: json['autoTranscription'] as bool? ?? true,
    criticalAlerts: json['criticalAlerts'] as bool? ?? true,
    offlineSync: json['offlineSync'] as bool? ?? true,
    streamUrl: json['streamUrl'] as String?,
    serverUrl: json['serverUrl'] as String?,
    activeProjectId: json['activeProjectId'] as String?,
  );

  final ThemePreference theme;
  final CameraSource defaultSource;
  final bool detectionOverlay;
  final bool autoTranscription;
  final bool criticalAlerts;
  final bool offlineSync;

  /// Overrides `AppConfig.streamUrl` when set from the settings screen.
  final String? streamUrl;

  /// Overrides `API_BASE_URL` so the app can follow the server across
  /// networks without being built again.
  final String? serverUrl;
  final String? activeProjectId;

  AppPreferences copyWith({
    ThemePreference? theme,
    CameraSource? defaultSource,
    bool? detectionOverlay,
    bool? autoTranscription,
    bool? criticalAlerts,
    bool? offlineSync,
    String? streamUrl,
    bool clearStreamUrl = false,
    String? serverUrl,
    bool clearServerUrl = false,
    String? activeProjectId,
  }) {
    return AppPreferences(
      theme: theme ?? this.theme,
      defaultSource: defaultSource ?? this.defaultSource,
      detectionOverlay: detectionOverlay ?? this.detectionOverlay,
      autoTranscription: autoTranscription ?? this.autoTranscription,
      criticalAlerts: criticalAlerts ?? this.criticalAlerts,
      offlineSync: offlineSync ?? this.offlineSync,
      streamUrl: clearStreamUrl ? null : (streamUrl ?? this.streamUrl),
      serverUrl: clearServerUrl ? null : (serverUrl ?? this.serverUrl),
      activeProjectId: activeProjectId ?? this.activeProjectId,
    );
  }

  Map<String, dynamic> toJson() => {
    'theme': theme.name,
    'defaultSource': defaultSource.name,
    'detectionOverlay': detectionOverlay,
    'autoTranscription': autoTranscription,
    'criticalAlerts': criticalAlerts,
    'offlineSync': offlineSync,
    'streamUrl': streamUrl,
    'serverUrl': serverUrl,
    'activeProjectId': activeProjectId,
  };
}
