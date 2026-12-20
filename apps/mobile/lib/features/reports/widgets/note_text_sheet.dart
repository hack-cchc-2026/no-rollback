import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';

/// Corrects the text of a note (usually a transcription) without leaving the
/// report. Returns the new text, or null when it was dismissed.
Future<String?> showNoteTextSheet(
  BuildContext context, {
  required String text,
}) => showObraBottomSheet<String>(
  context,
  title: 'Corregir la nota',
  builder: (_) => _NoteTextForm(text: text),
);

class _NoteTextForm extends StatefulWidget {
  const _NoteTextForm({required this.text});

  final String text;

  @override
  State<_NoteTextForm> createState() => _NoteTextFormState();
}

class _NoteTextFormState extends State<_NoteTextForm> {
  late final _controller = TextEditingController(text: widget.text);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'El texto no puede quedar vacío');
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: 'Texto de la nota',
            errorText: _error,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ObraButton.primary(label: 'Guardar texto', onPressed: _submit),
      ],
    );
  }
}
