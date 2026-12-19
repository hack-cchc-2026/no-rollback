import 'package:permission_handler/permission_handler.dart';

enum AppPermission { camera, microphone }

enum PermissionResult { granted, denied, permanentlyDenied }

abstract interface class PermissionService {
  Future<PermissionResult> status(AppPermission permission);

  /// Shows the system prompt when the OS still allows it.
  Future<PermissionResult> request(AppPermission permission);

  /// Opens the app page in the system settings.
  Future<bool> openSettings();
}

class SystemPermissionService implements PermissionService {
  const SystemPermissionService();

  Permission _map(AppPermission permission) => switch (permission) {
    AppPermission.camera => Permission.camera,
    AppPermission.microphone => Permission.microphone,
  };

  PermissionResult _result(PermissionStatus status) {
    if (status.isGranted || status.isLimited) return PermissionResult.granted;
    if (status.isPermanentlyDenied || status.isRestricted) {
      return PermissionResult.permanentlyDenied;
    }
    return PermissionResult.denied;
  }

  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      _result(await _map(permission).status);

  @override
  Future<PermissionResult> request(AppPermission permission) async =>
      _result(await _map(permission).request());

  @override
  Future<bool> openSettings() => openAppSettings();
}
