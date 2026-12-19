abstract final class AppRoutes {
  static const home = '/';
  static const history = '/history';
  static const inspection = '/inspection';
  static const incidents = '/incidents';
  static const settings = '/settings';

  static const liveInspection = '/inspection/live';
  static const assistant = '/inspection/assistant';
  static const capture = '/inspection/capture';
  static const videoPlayer = '/inspection/video';
  static const incidentDetail = '/incidents/:id';
  static const report = '/reports/:id';
  static const devices = '/devices';
  static const qrScan = '/devices/scan';
  static const profile = '/settings/profile';
  static const componentGallery = '/debug/components';

  static String incident(String id) => '/incidents/$id';
  static String reportOf(String id) => '/reports/$id';
}
