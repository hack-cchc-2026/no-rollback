import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

/// Exact name of the project the reports are about.
final analyticsProjectProvider = FutureProvider<String>(
  (ref) async => (await ref.watch(activeProjectProvider.future)).name,
);
