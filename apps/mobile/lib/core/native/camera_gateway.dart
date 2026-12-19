import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';

/// An open phone camera. The capture screen only knows this contract.
abstract interface class CameraSession {
  Widget buildPreview();

  /// Returns the path of a temporary JPEG.
  Future<String> takePicture();

  Future<void> startVideoRecording();

  /// Returns the path of a temporary video file.
  Future<String> stopVideoRecording();

  bool get isRecordingVideo;

  /// Releases the camera.
  Future<void> dispose();
}

abstract interface class CameraGateway {
  /// [withAudio] is needed only to record video with sound.
  Future<CameraSession> open({required bool withAudio});
}

class PluginCameraGateway implements CameraGateway {
  const PluginCameraGateway();

  @override
  Future<CameraSession> open({required bool withAudio}) async {
    final List<CameraDescription> cameras;
    try {
      cameras = await availableCameras();
    } on CameraException {
      throw const AppFailure('No se pudo acceder a la cámara del teléfono');
    }
    if (cameras.isEmpty) {
      throw const AppFailure('Este teléfono no tiene cámara disponible');
    }
    final description = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );
    final controller = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: withAudio,
    );
    try {
      await controller.initialize();
    } on CameraException catch (error) {
      await controller.dispose();
      throw AppFailure(
        error.code == 'CameraAccessDenied'
            ? 'La cámara no tiene permiso'
            : 'No se pudo iniciar la cámara',
      );
    }
    return _PluginCameraSession(controller);
  }
}

class _PluginCameraSession implements CameraSession {
  _PluginCameraSession(this._controller);

  final CameraController _controller;

  @override
  Widget buildPreview() => CameraPreview(_controller);

  @override
  bool get isRecordingVideo => _controller.value.isRecordingVideo;

  @override
  Future<String> takePicture() async => (await _controller.takePicture()).path;

  @override
  Future<void> startVideoRecording() => _controller.startVideoRecording();

  @override
  Future<String> stopVideoRecording() async =>
      (await _controller.stopVideoRecording()).path;

  @override
  Future<void> dispose() async {
    if (_controller.value.isRecordingVideo) {
      await _controller.stopVideoRecording();
    }
    await _controller.dispose();
  }
}
