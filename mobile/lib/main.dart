import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'story_repository.dart';

void main() => runApp(PictoStoryApp(repository: StoryRepository()));

class PictoStoryApp extends StatelessWidget {
  const PictoStoryApp({super.key, required this.repository});
  final StoryRepository repository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PictoStory',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1E88E5), useMaterial3: true, fontFamily: 'Roboto'),
      home: HomeScreen(repository: repository),
    );
  }
}
