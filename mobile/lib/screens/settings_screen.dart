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
            const _Section('Affichage'),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              secondary: const Icon(Icons.dark_mode),
              title: const Text('Mode sombre', style: TextStyle(fontSize: 18)),
              subtitle: const Text('Fond foncé et texte clair.', style: TextStyle(fontSize: 15)),
              value: settings.darkMode,
              onChanged: (v) => settings.darkMode = v,
            ),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              secondary: const Icon(Icons.format_bold),
              title: const Text('Texte en gras', style: TextStyle(fontSize: 18)),
              subtitle: const Text('Tous les textes de l’appli sont écrits en gras.', style: TextStyle(fontSize: 15)),
              value: settings.boldText,
              onChanged: (v) => settings.boldText = v,
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.format_size),
              title: const Text('Taille du texte', style: TextStyle(fontSize: 18)),
              subtitle: Row(
                children: [
                  const Text('A', style: TextStyle(fontSize: 14)),
                  Expanded(
                    // Crans bien visibles : un point par taille possible.
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 5),
                        activeTickMarkColor: Theme.of(context).colorScheme.onPrimary,
                        inactiveTickMarkColor: Theme.of(context).colorScheme.primary,
                        showValueIndicator: ShowValueIndicator.onDrag,
                      ),
                      child: Slider(
                        value: settings.textScaleStep.toDouble(),
                        min: 0,
                        max: (Settings.textScales.length - 1).toDouble(),
                        divisions: Settings.textScales.length - 1,
                        label: '${(settings.textScale * 100).round()} %',
                        onChanged: (v) => settings.textScaleStep = v.round(),
                      ),
                    ),
                  ),
                  const Text('A', style: TextStyle(fontSize: 28)),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(96, 0, 24, 16),
              child: Text('Le loup mange une pomme.', style: TextStyle(fontSize: 22)),
            ),
            const Divider(height: 32),
            const _Section('Lecture'),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              secondary: const Icon(Icons.view_module),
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

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
    child: Text(
      title,
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.primary),
    ),
  );
}
