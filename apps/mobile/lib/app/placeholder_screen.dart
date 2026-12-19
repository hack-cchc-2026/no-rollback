import 'package:material_ui/material_ui.dart';

/// Temporary screen for routes whose feature has not been built yet.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Text(
          'Pantalla en construcción',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    );
  }
}
