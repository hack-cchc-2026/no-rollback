import 'package:obravision_mobile/features/inspection/data/assistant_service.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';

/// With the real backend the agent has no endpoint: the observation is saved
/// and no suggestions are invented.
class NoAssistantService implements AssistantService {
  const NoAssistantService();

  @override
  Future<AssistantReply> analyze({
    required String text,
    required Inspection inspection,
  }) async => const AssistantReply(summary: '', suggestions: []);
}
