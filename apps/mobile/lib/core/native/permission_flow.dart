import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/native_providers.dart';
import 'package:obravision_mobile/core/native/permission_service.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';

String _reason(AppPermission permission) => switch (permission) {
  AppPermission.camera =>
    'ObraVision usa la cámara para tomar fotos de evidencia y grabar video '
        'cuando tú lo pides.',
  AppPermission.microphone =>
    'ObraVision usa el micrófono para grabar tus observaciones de voz. '
        'Solo graba mientras pulsas el micrófono.',
};

String _name(AppPermission permission) => switch (permission) {
  AppPermission.camera => 'la cámara',
  AppPermission.microphone => 'el micrófono',
};

/// Returns true when [permission] is granted. Otherwise explains why it is
/// needed and, when the system will not ask again, offers the app settings.
Future<bool> ensurePermission(
  BuildContext context,
  WidgetRef ref,
  AppPermission permission,
) async {
  final service = ref.read(permissionServiceProvider);
  var result = await service.status(permission);
  if (result == PermissionResult.granted) return true;
  if (result == PermissionResult.denied) {
    result = await service.request(permission);
    if (result == PermissionResult.granted) return true;
  }
  if (!context.mounted) return false;

  if (result == PermissionResult.permanentlyDenied) {
    final openSettings = await showObraConfirmDialog(
      context,
      title: 'Permiso de ${_name(permission)} desactivado',
      message:
          '${_reason(permission)}\n\nActívalo en los ajustes del teléfono '
          'para continuar.',
      confirmLabel: 'Abrir ajustes',
      cancelLabel: 'Ahora no',
    );
    if (openSettings) await service.openSettings();
  } else {
    await showObraConfirmDialog(
      context,
      title: 'Necesitamos acceso a ${_name(permission)}',
      message: _reason(permission),
      confirmLabel: 'Entendido',
      cancelLabel: 'Cerrar',
    );
  }
  return false;
}
