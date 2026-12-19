import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';
import 'package:obravision_mobile/features/incidents/data/incident_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';

/// Manual findings never carry the "vision" source: only the detector
/// produces helmet and vest incidents (D-018).
const manualIncidentTypes = [
  IncidentType.missingGuardrail,
  IncidentType.openElectricalPanel,
  IncidentType.other,
];

Future<void> showManualIncidentSheet(
  BuildContext context,
  WidgetRef ref,
  Inspection inspection,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final draft = await showObraBottomSheet<NewIncident>(
    context,
    title: 'Registrar hallazgo',
    builder: (_) => _ManualIncidentForm(inspection: inspection),
  );
  if (draft == null) return;
  try {
    await ref.read(inspectionActionsProvider).addManualIncident(draft);
    messenger.showSnackBar(
      const SnackBar(content: Text('Hallazgo registrado')),
    );
  } on AppFailure catch (failure) {
    messenger.showSnackBar(SnackBar(content: Text(failure.message)));
  }
}

class _ManualIncidentForm extends StatefulWidget {
  const _ManualIncidentForm({required this.inspection});

  final Inspection inspection;

  @override
  State<_ManualIncidentForm> createState() => _ManualIncidentFormState();
}

class _ManualIncidentFormState extends State<_ManualIncidentForm> {
  IncidentType _type = manualIncidentTypes.first;
  IncidentSeverity _severity = IncidentSeverity.critical;
  late final TextEditingController _location = TextEditingController(
    text: widget.inspection.location,
  );
  final _description = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _location.dispose();
    _description.dispose();
    super.dispose();
  }

  void _submit() {
    final location = _location.text.trim();
    if (location.isEmpty) {
      setState(() => _error = 'Indica la ubicación');
      return;
    }
    Navigator.of(context).pop(
      NewIncident(
        inspectionId: widget.inspection.id,
        type: _type,
        severity: _severity,
        source: IncidentSource.manual,
        location: location,
        description: _description.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<IncidentType>(
          initialValue: _type,
          decoration: const InputDecoration(labelText: 'Tipo'),
          items: [
            for (final type in manualIncidentTypes)
              DropdownMenuItem(value: type, child: Text(type.defaultTitle)),
          ],
          onChanged: (type) => setState(() => _type = type ?? _type),
        ),
        const SizedBox(height: AppSpacing.md),
        SegmentedButton<IncidentSeverity>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: IncidentSeverity.critical,
              label: Text('Crítica'),
            ),
            ButtonSegment(
              value: IncidentSeverity.warning,
              label: Text('Advertencia'),
            ),
          ],
          selected: {_severity},
          onSelectionChanged: (value) =>
              setState(() => _severity = value.first),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _location,
          decoration: InputDecoration(
            labelText: 'Ubicación',
            errorText: _error,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _description,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Descripción (opcional)',
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ObraButton.primary(label: 'Registrar', onPressed: _submit),
      ],
    );
  }
}
