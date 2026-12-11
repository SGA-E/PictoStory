import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'settings.dart';
import 'story_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = Settings();
  await settings.load();
  runApp(PictoStoryApp(repository: StoryRepository(), settings: settings));
}

class PictoStoryApp extends StatelessWidget {
  const PictoStoryApp({super.key, required this.repository, required this.settings});
  final StoryRepository repository;
  final Settings settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        title: 'PictoStory',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: settings.darkMode ? ThemeMode.dark : ThemeMode.light,
        // Taille et graisse du texte choisies dans les réglages, pour tous les écrans.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(settings.textScale), boldText: settings.boldText),
          child: child!,
        ),
        home: HomeScreen(repository: repository, settings: settings),
      ),
    );
  }
}

ThemeData _theme(Brightness brightness) => ThemeData(
  colorSchemeSeed: const Color(0xFF1E88E5),
  brightness: brightness,
  useMaterial3: true,
  fontFamily: 'Roboto',
);
