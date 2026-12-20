import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef Clock = DateTime Function();

/// Single time source so tests and the mock seed can control "now".
final clockProvider = Provider<Clock>((ref) => DateTime.now);
