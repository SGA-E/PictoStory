import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../ocr.dart';

/// Photos des pages : prises avec l'appareil ou choisies dans la galerie.
abstract class PhotoSource {
  Future<List<String>> take();
  Future<List<String>> choose();
}

class ImagePickerSource implements PhotoSource {
  final _picker = ImagePicker();

  @override
  Future<List<String>> take() async {
    final photo = await _picker.pickImage(source: ImageSource.camera);
    return [if (photo != null) photo.path];
  }

  @override
  Future<List<String>> choose() async => [for (final f in await _picker.pickMultiImage()) f.path];
}

/// Nouvelle histoire : l'enseignant photographie les pages, l'appli en lit le
/// texte, l'enseignant le relit et le corrige, puis l'enregistre.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key, required this.reader, required this.photos, required this.onSave});

  final TextReader reader;
  final PhotoSource photos;
  final Future<void> Function(String title, String text) onSave;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _title = TextEditingController();
  final _text = TextEditingController();
  final _pages = <String>[];
  bool _reading = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _add(Future<List<String>> Function() pick) async {
    final paths = await pick();
    if (paths.isEmpty) return;
    setState(() {
      _reading = true;
      _error = null;
    });
    for (final path in paths) {
      try {
        final text = await widget.reader.read(path);
        _pages.add(path);
        // Chaque page vient à la suite du texte déjà lu.
        final before = _text.text.trim();
        _text.text = [if (before.isNotEmpty) before, if (text.isNotEmpty) text].join('\n\n');
        if (text.isEmpty) _error = 'Aucun texte trouvé sur une des photos. Reprenez-la de plus près, bien à plat.';
      } catch (e) {
        _error = 'La photo n’a pas pu être lue ($e).';
      }
    }
    if (mounted) setState(() => _reading = false);
  }

  bool get _canSave => _title.text.trim().isNotEmpty && _text.text.trim().isNotEmpty && !_reading;

  Future<void> _save() async {
    await widget.onSave(_title.text.trim(), _text.text.trim());
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle histoire')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
        children: [
          TextField(
            controller: _title,
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(labelText: 'Titre de l’histoire'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _reading ? null : () => _add(widget.photos.take),
                icon: const Icon(Icons.photo_camera),
                label: const Text('Prendre une page en photo'),
              ),
              OutlinedButton.icon(
                onPressed: _reading ? null : () => _add(widget.photos.choose),
                icon: const Icon(Icons.photo_library),
                label: const Text('Choisir des photos'),
              ),
            ],
          ),
          if (_pages.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _pages.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => _Thumbnail(path: _pages[i], number: i + 1),
              ),
            ),
          ],
          if (_reading) ...[
            const SizedBox(height: 16),
            const Row(children: [
              SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
              SizedBox(width: 12),
              Text('Lecture de la page…', style: TextStyle(fontSize: 16)),
            ]),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 16)),
          ],
          const SizedBox(height: 24),
          const Text(
            'Relisez le texte et corrigez-le : la lecture d’une photo fait parfois des erreurs '
            '(lettres mal lues, mots coupés, titre en écriture attachée).',
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('texte'),
            controller: _text,
            minLines: 8,
            maxLines: null,
            style: const TextStyle(fontSize: 20, height: 1.5),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'Le texte lu sur les photos apparaît ici. Vous pouvez aussi le taper.',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _canSave ? _save : null,
        backgroundColor: _canSave ? null : Theme.of(context).disabledColor.withValues(alpha: 0.2),
        icon: const Icon(Icons.check),
        label: const Text('Enregistrer'),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.path, required this.number});
  final String path;
  final int number;

  @override
  Widget build(BuildContext context) {
    final image = kIsWeb
        ? Image.network(path, width: 72, height: 96, fit: BoxFit.cover)
        : Image.file(File(path), width: 72, height: 96, fit: BoxFit.cover);
    return Stack(
      children: [
        ClipRRect(borderRadius: BorderRadius.circular(8), child: image),
        Positioned(
          left: 4,
          top: 4,
          child: CircleAvatar(radius: 12, child: Text('$number', style: const TextStyle(fontSize: 12))),
        ),
      ],
    );
  }
}
