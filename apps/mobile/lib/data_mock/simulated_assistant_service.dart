import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/data/assistant_service.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';

/// Keyword rules standing in for the report agent, which does not exist yet.
/// Every reply is flagged as simulated.
class SimulatedAssistantService implements AssistantService {
  SimulatedAssistantService(this._simulation);

  final MockSimulation _simulation;

  static String _normalize(String text) => text
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');

  @override
  Future<AssistantReply> analyze({
    required String text,
    required Inspection inspection,
  }) async {
    await _simulation.gate();
    final normalized = _normalize(text);
    final place = inspection.location;
    final suggestions = <AssistantSuggestion>[
      if (normalized.contains('baranda'))
        AssistantSuggestion(
          type: IncidentType.missingGuardrail,
          title: IncidentType.missingGuardrail.defaultTitle,
          severity: IncidentSeverity.critical,
          actionTitle: 'Instalar baranda en $place',
          responsible: 'Jefe de obra',
        ),
      if (RegExp('tablero|electric|cable').hasMatch(normalized))
        AssistantSuggestion(
          type: IncidentType.openElectricalPanel,
          title: IncidentType.openElectricalPanel.defaultTitle,
          severity: IncidentSeverity.critical,
          actionTitle: 'Cerrar y señalizar el tablero en $place',
          responsible: 'Electricista de turno',
        ),
      if (normalized.contains('chaleco'))
        const AssistantSuggestion(
          type: IncidentType.other,
          title: 'Operario sin chaleco reflectante',
          severity: IncidentSeverity.warning,
          actionTitle: 'Reponer chaleco en la zona de trabajo',
          responsible: 'Capataz de turno',
        ),
      if (normalized.contains('casco'))
        const AssistantSuggestion(
          type: IncidentType.other,
          title: 'Operario sin casco',
          severity: IncidentSeverity.warning,
          actionTitle: 'Exigir casco en la zona de trabajo',
          responsible: 'Capataz de turno',
        ),
    ];
    final count = suggestions.length;
    return AssistantReply(
      simulated: true,
      summary: count == 0
          ? 'No identifiqué riesgos en esta observación. Queda guardada en la '
                'sesión.'
          : 'Identifiqué $count ${count == 1 ? 'posible riesgo' : 'posibles riesgos'}. '
                'Revisa cada uno y confirma los que correspondan.',
      suggestions: suggestions,
    );
  }
}
