import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/features/devices/models/hardware_kit.dart';

final kitProvider = FutureProvider<HardwareKit?>(
  (ref) => ref.watch(deviceRepositoryProvider).currentKit(),
);
