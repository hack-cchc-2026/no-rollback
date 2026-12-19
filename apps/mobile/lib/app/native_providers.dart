import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/core/native/audio_player_service.dart';
import 'package:obravision_mobile/core/native/audio_recorder_service.dart';
import 'package:obravision_mobile/core/native/camera_gateway.dart';
import 'package:obravision_mobile/core/native/media_storage.dart';
import 'package:obravision_mobile/core/native/permission_service.dart';

/// Device capabilities behind interfaces so tests can replace them.
final permissionServiceProvider = Provider<PermissionService>(
  (ref) => const SystemPermissionService(),
);

final cameraGatewayProvider = Provider<CameraGateway>(
  (ref) => const PluginCameraGateway(),
);

final mediaStorageProvider = Provider<MediaStorage>(
  (ref) => LocalMediaStorage(),
);

/// A new recorder per use; the owner must dispose it.
final audioRecorderFactoryProvider = Provider<AudioRecorderService Function()>(
  (ref) => PluginAudioRecorderService.new,
);

final audioPlayerFactoryProvider = Provider<AudioPlayerService Function()>(
  (ref) => PluginAudioPlayerService.new,
);
