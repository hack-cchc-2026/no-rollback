import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/app_shell.dart';
import 'package:obravision_mobile/app/placeholder_screen.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/widgets/component_gallery.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

GoRoute _screen(String path, String title, {List<RouteBase>? routes}) {
  return GoRoute(
    path: path,
    builder: (context, state) => PlaceholderScreen(title: title),
    routes: routes ?? const [],
  );
}

GoRoute _fullScreen(String path, String title) {
  return GoRoute(
    path: path,
    parentNavigatorKey: _rootNavigatorKey,
    builder: (context, state) => PlaceholderScreen(title: title),
  );
}

GoRouter buildRouter({String initialLocation = AppRoutes.home}) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: initialLocation,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [_screen(AppRoutes.home, 'Inicio')]),
          StatefulShellBranch(
            routes: [_screen(AppRoutes.history, 'Historial')],
          ),
          StatefulShellBranch(
            routes: [_screen(AppRoutes.inspection, 'Nueva inspección')],
          ),
          StatefulShellBranch(
            routes: [_screen(AppRoutes.incidents, 'Incidencias')],
          ),
          StatefulShellBranch(
            routes: [_screen(AppRoutes.settings, 'Configuración')],
          ),
        ],
      ),
      _fullScreen(AppRoutes.liveInspection, 'Inspección en vivo'),
      _fullScreen(AppRoutes.assistant, 'Agente inteligente'),
      _fullScreen(AppRoutes.incidentDetail, 'Detalle de incidencia'),
      _fullScreen(AppRoutes.report, 'Informe de inspección'),
      _fullScreen(AppRoutes.devices, 'Dispositivos'),
      _fullScreen(AppRoutes.qrScan, 'Vincular kit'),
      _fullScreen(AppRoutes.profile, 'Perfil del supervisor'),
      if (kDebugMode)
        GoRoute(
          path: AppRoutes.componentGallery,
          parentNavigatorKey: _rootNavigatorKey,
          builder: (context, state) => const ComponentGallery(),
        ),
    ],
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  final router = buildRouter();
  ref.onDispose(router.dispose);
  return router;
});
