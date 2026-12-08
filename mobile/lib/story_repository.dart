import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';

class StoryEntry {
  StoryEntry(this.id, this.title, {this.text, this.analysed = false});
  final String id;
  final String title;

  /// Texte d'une histoire ajoutée par photo, relu par l'enseignant.
  /// null pour une histoire fournie avec l'appli.
  final String? text;

  /// L'histoire ajoutée a été analysée (pronoms, pictogrammes).
  bool analysed;

  bool get pending => text != null && !analysed;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'text': text, 'analysed': analysed};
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
  List<StoryEntry>? _added;

  /// Histoires ajoutées par photo, gardées dans ajoutees.json sur la tablette.
  Future<List<StoryEntry>> _addedEntries() async {
    if (_added != null) return _added!;
    final dir = await _saveDir();
    final file = dir == null ? null : File('${dir.path}/ajoutees.json');
    if (file == null || !await file.exists()) return _added = [];
    final raw = jsonDecode(await file.readAsString()) as List;
    return _added = [
      for (final e in raw)
        StoryEntry(e['id'] as String, e['title'] as String,
            text: e['text'] as String?, analysed: e['analysed'] as bool? ?? false),
    ];
  }

  /// Ajoute une histoire dont l'enseignant a relu le texte.
  Future<StoryEntry> addText(String title, String text) async {
    final added = await _addedEntries();
    final entry = StoryEntry('ajout_${DateTime.now().millisecondsSinceEpoch}', title, text: text);
    added.add(entry);
    await _writeAdded();
    return entry;
  }

  Future<void> _writeAdded() async {
    final dir = await _saveDir();
    if (dir == null || _added == null) return;
    await File('${dir.path}/ajoutees.json').writeAsString(jsonEncode([for (final e in _added!) e.toJson()]));
  }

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
      ...await _addedEntries(),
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
    if (entry.text != null && !entry.analysed) {
      entry.analysed = true;
      await _writeAdded();
    }
    final dir = await _saveDir();
    if (dir == null) return;
    await File('${dir.path}/${entry.id}.json').writeAsString(jsonEncode(story.toJson()));
  }
}
