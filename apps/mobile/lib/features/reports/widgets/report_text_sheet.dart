import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';

typedef ReportTexts = ({String summary, String notes});

/// Edits the executive summary and the supervisor notes of a draft.
Future<ReportTexts?> showReportTextSheet(
  BuildContext context, {
  required String summary,
  required String notes,
}) => showObraBottomSheet<ReportTexts>(
  context,
  title: 'Editar informe',
  builder: (_) => _ReportTextForm(summary: summary, notes: notes),
);

class _ReportTextForm extends StatefulWidget {
  const _ReportTextForm({required this.summary, required this.notes});

  final String summary;
  final String notes;

  @override
  State<_ReportTextForm> createState() => _ReportTextFormState();
}

class _ReportTextFormState extends State<_ReportTextForm> {
  late final _summary = TextEditingController(text: widget.summary);
  late final _notes = TextEditingController(text: widget.notes);
  String? _error;

  @override
  void dispose() {
    _summary.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _submit() {
    final summary = _summary.text.trim();
    if (summary.isEmpty) {
      setState(() => _error = 'El resumen no puede quedar vacío');
      return;
    }
    Navigator.of(context).pop((summary: summary, notes: _notes.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _summary,
          minLines: 3,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: 'Resumen ejecutivo',
            errorText: _error,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _notes,
          minLines: 3,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Observaciones del supervisor',
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ObraButton.primary(label: 'Guardar cambios', onPressed: _submit),
      ],
    );
  }
}
