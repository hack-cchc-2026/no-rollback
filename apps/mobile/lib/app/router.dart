import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/app_shell.dart';
import 'package:obravision_mobile/app/placeholder_screen.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/widgets/component_gallery.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/screens/patterns_screen.dart';
import 'package:obravision_mobile/features/analytics/screens/period_report_screen.dart';
import 'package:obravision_mobile/features/history/screens/history_screen.dart';
import 'package:obravision_mobile/features/home/screens/home_screen.dart';
import 'package:obravision_mobile/features/incidents/screens/incident_detail_screen.dart';
import 'package:obravision_mobile/features/incidents/screens/incidents_screen.dart';
import 'package:obravision_mobile/features/inspection/screens/assistant_screen.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/screens/capture_screen.dart';
import 'package:obravision_mobile/features/inspection/screens/live_inspection_screen.dart';
import 'package:obravision_mobile/features/inspection/screens/new_inspection_screen.dart';
import 'package:obravision_mobile/features/inspection/screens/video_player_screen.dart';
import 'package:obravision_mobile/features/recommendations/screens/recommendation_detail_screen.dart';
import 'package:obravision_mobile/features/recordings/screens/recording_detail_screen.dart';
import 'package:obravision_mobile/features/recordings/screens/recordings_screen.dart';
import 'package:obravision_mobile/features/reports/screens/report_screen.dart';
import 'package:obravision_mobile/features/settings/screens/profile_screen.dart';
import 'package:obravision_mobile/features/settings/screens/settings_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

GoRoute _fullScreen(String path, String title) {
  return GoRoute(
    path: path,
    parentNavigatorKey: _rootNavigatorKey,
    builder: (context, state) => PlaceholderScreen(title: title),
  );
}

DateTime _dateParam(GoRouterState state) =>
    DateTime.tryParse(state.pathParameters['date']!) ?? DateTime.now();

GoRouter buildRouter({String initialLocation = AppRoutes.home}) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: initialLocation,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.history,
                builder: (context, state) => const HistoryScreen(),
                routes: [
                  GoRoute(
                    path: 'recommendations/:id',
                    builder: (context, state) => RecommendationDetailScreen(
                      recommendationId: state.pathParameters['id']!,
                    ),
                  ),
                  GoRoute(
                    path: 'recordings',
                    builder: (context, state) => const RecordingsScreen(),
                    routes: [
                      GoRoute(
                        path: ':id',
                        builder: (context, state) => RecordingDetailScreen(
                          recordingId: state.pathParameters['id']!,
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'patterns',
                    builder: (context, state) => const PatternsScreen(),
                  ),
                  GoRoute(
                    path: 'day/:date',
                    builder: (context, state) => PeriodReportScreen(
                      period: SummaryPeriod.day,
                      date: _dateParam(state),
                    ),
                  ),
                  GoRoute(
                    path: 'week/:date',
                    builder: (context, state) => PeriodReportScreen(
                      period: SummaryPeriod.week,
                      date: _dateParam(state),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.inspection,
                builder: (context, state) => const NewInspectionScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.incidents,
                builder: (context, state) => const IncidentsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.liveInspection,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const LiveInspectionScreen(),
      ),
      GoRoute(
        path: AppRoutes.assistant,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const AssistantScreen(),
      ),
      GoRoute(
        path: AppRoutes.capture,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const CaptureScreen(),
      ),
      GoRoute(
        path: AppRoutes.videoPlayer,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final extra = state.extra!;
          if (extra is VideoPlayerArgs) {
            return VideoPlayerScreen(
              evidence: extra.evidence,
              startAt: extra.startAt,
            );
          }
          return VideoPlayerScreen(evidence: extra as Evidence);
        },
      ),
      GoRoute(
        path: AppRoutes.incidentDetail,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => IncidentDetailScreen(
          incidentId: state.pathParameters['id']!,
          fromReport: state.extra == true,
        ),
      ),
      GoRoute(
        path: AppRoutes.report,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            ReportScreen(inspectionId: state.pathParameters['id']!),
      ),
      _fullScreen(AppRoutes.devices, 'Dispositivos'),
      _fullScreen(AppRoutes.qrScan, 'Vincular kit'),
      GoRoute(
        path: AppRoutes.profile,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ProfileScreen(),
      ),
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
