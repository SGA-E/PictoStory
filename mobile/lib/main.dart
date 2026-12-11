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
    return MaterialApp(
      title: 'PictoStory',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1E88E5), useMaterial3: true, fontFamily: 'Roboto'),
      home: HomeScreen(repository: repository, settings: settings),
    );
  }
}
