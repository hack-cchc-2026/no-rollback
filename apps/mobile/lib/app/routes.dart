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
  static const patterns = '/history/patterns';
  static const recordings = '/history/recordings';
  static const recording = '/history/recordings/:id';
  static const recommendation = '/history/recommendations/:id';
  static const dayReport = '/history/day/:date';
  static const weekReport = '/history/week/:date';
  static const devices = '/devices';
  static const qrScan = '/devices/scan';
  static const profile = '/settings/profile';
  static const componentGallery = '/debug/components';

  static String incident(String id) => '/incidents/$id';
  static String reportOf(String id) => '/reports/$id';

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String recordingOf(String id) => '/history/recordings/$id';
  static String recommendationOf(String id) => '/history/recommendations/$id';
  static String dayReportOf(DateTime day) => '/history/day/${_day(day)}';
  static String weekReportOf(DateTime day) => '/history/week/${_day(day)}';
}
