import 'package:material_ui/material_ui.dart';

import '../settings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.settings});
  final Settings settings;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: Text('Lecture', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: const Text('Tous les mots en cartes', style: TextStyle(fontSize: 18)),
              subtitle: Text(
                settings.allWordsInCards ? 'Chaque mot est dans une carte, même sans pictogramme.' : 'Seuls les mots avec un pictogramme ou un personnage sont dans une carte ; les autres restent en texte simple.',
                style: const TextStyle(fontSize: 15),
              ),
              value: settings.allWordsInCards,
              onChanged: (v) => settings.allWordsInCards = v,
            ),
          ],
        ),
      ),
    );
  }
}
