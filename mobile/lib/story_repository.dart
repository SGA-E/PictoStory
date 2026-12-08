import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';

class StoryEntry {
  const StoryEntry(this.id, this.title);
  final String id;
  final String title;
}

/// Charge les histoires fournies avec l'application, et garde sur la tablette
/// les choix de l'enseignant (une copie de l'histoire par fichier).
class StoryRepository {
  StoryRepository({AssetBundle? bundle, Future<Directory?> Function()? saveDir})
      : _bundle = bundle ?? rootBundle,
        _saveDir = saveDir ?? _defaultSaveDir;

  final AssetBundle _bundle;
  final Future<Directory?> Function() _saveDir;
  final Map<String, Story> _memory = {};

  static Future<Directory?> _defaultSaveDir() async {
    if (kIsWeb) return null; // aperçu dans le navigateur : rien n'est écrit
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/histoires');
    await dir.create(recursive: true);
    return dir;
  }

  Future<List<StoryEntry>> list() async {
    final raw = jsonDecode(await _bundle.loadString('assets/histoires/index.json')) as List;
    return [
      for (final e in raw) StoryEntry(e['id'] as String, e['title'] as String),
    ];
  }

  Future<Story> load(StoryEntry entry) async {
    final cached = _memory[entry.id];
    if (cached != null) return cached;
    final dir = await _saveDir();
    final saved = dir == null ? null : File('${dir.path}/${entry.id}.json');
    final String text;
    if (saved != null && await saved.exists()) {
      text = await saved.readAsString();
    } else {
      text = await _bundle.loadString('assets/histoires/${entry.id}.json');
    }
    final story = Story.fromJson(jsonDecode(text) as Map<String, dynamic>, title: entry.title);
    _memory[entry.id] = story;
    return story;
  }

  Future<void> save(StoryEntry entry, Story story) async {
    _memory[entry.id] = story;
    final dir = await _saveDir();
    if (dir == null) return;
    await File('${dir.path}/${entry.id}.json').writeAsString(jsonEncode(story.toJson()));
  }
}
