import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../picto_image.dart';
import '../theme.dart';
import '../words.dart';
import 'characters_screen.dart';

/// Écran de l'enseignant : tous les pronoms de l'histoire sont affichés avec
/// ce qu'ils désignent, et chaque mot avec son pictogramme. Ce dont
/// l'application n'est pas sûre est surligné en orange ; un appui ouvre les
/// choix, un second appui corrige.
class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key, required this.story, required this.onChanged, this.onRead});

  final Story story;
  final Future<void> Function() onChanged;
  final VoidCallback? onRead;

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  final _keys = <TokenRef, GlobalKey>{};

  Story get story => widget.story;

  Future<void> _editCharacters() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => CharactersScreen(story: story, onSaved: widget.onChanged)),
    );
    if (mounted) setState(() {});
  }

  GlobalKey _keyFor(TokenRef ref) => _keys.putIfAbsent(ref, GlobalKey.new);

  Future<void> _choose(TokenRef ref) async {
    final token = story.tokenAt(ref);
    final current = token.characterId ?? token.referent;
    final options = [...token.referenceOptions];
    if (current != null && !options.contains(current)) options.insert(0, current);
    // Le bon personnage n'est pas toujours parmi les choix calculés : on
    // propose aussi tous les autres personnages de l'histoire.
    for (final c in story.characters) {
      if (!options.contains(c.id)) options.add(c.id);
    }

    final picked = await showModalBottomSheet<_Choice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _ChoiceSheet(
        story: story,
        token: token,
        sentence: story.textOf(story.readingSentences.firstWhere((r) => r.contains(ref))),
        options: options,
        current: current,
      ),
    );
    if (picked == null) return;
    setState(() => story.validateReference(ref, picked.value));
    await widget.onChanged();
    if (!mounted) return;
    _scrollToNext();
  }

  Future<void> _choosePicto(TokenRef ref) async {
    final token = story.tokenAt(ref);
    final options = [
      if (token.pictogram != null) token.pictogram!,
      for (final c in token.candidates)
        if (c.id != token.pictogram?.id) c,
    ];
    final picked = await showModalBottomSheet<_PictoChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _PictoSheet(
        token: token,
        sentence: story.textOf(story.readingSentences.firstWhere((r) => r.contains(ref))),
        options: options,
      ),
    );
    if (picked == null) return;
    setState(() => story.validatePictogram(ref, picked.value));
    await widget.onChanged();
    if (!mounted) return;
    _scrollToNext();
  }

  void _check(TokenRef ref) =>
      story.tokenAt(ref).isPronoun ? _choose(ref) : _choosePicto(ref);

  void _scrollToNext() {
    final remaining = story.toCheck;
    if (remaining.isNotEmpty) _scrollTo(remaining.first);
  }

  void _scrollTo(TokenRef ref) {
    final ctx = _keys[ref]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), alignment: 0.3);
    }
  }

  @override
  Widget build(BuildContext context) {
    final toCheck = story.toCheck;
    return Scaffold(
      appBar: AppBar(
        title: Text(story.title),
        actions: [
          TextButton.icon(
            onPressed: _editCharacters,
            icon: const Icon(Icons.people),
            label: const Text('Personnages'),
          ),
        ],
      ),
      body: Column(
        children: [
          _StatusBar(
            pronouns: story.pronounsToCheck.length,
            pictos: story.pictosToCheck.length,
            onNext: toCheck.isEmpty ? null : () => _check(toCheck.first),
            onRead: toCheck.isEmpty ? widget.onRead : null,
          ),
          if (story.characters.isNotEmpty) _Legend(story: story),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final refs in story.readingSentences)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.start,
                        runSpacing: 8,
                        children: _words(refs),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _words(List<TokenRef> refs) {
    return [
      for (var k = 0; k < refs.length; k++)
        Padding(
          padding: EdgeInsets.only(
            right: k + 1 < refs.length && spaceAfter(story.tokenAt(refs[k]), story.tokenAt(refs[k + 1])) ? 6 : 0,
          ),
          child: _word(refs[k]),
        ),
    ];
  }

  Widget _word(TokenRef ref) {
    final token = story.tokenAt(ref);
    if (token.isPronoun) {
      return _PronounChip(key: _keyFor(ref), story: story, token: token, onTap: () => _choose(ref));
    }
    if (token.pictogram != null || token.candidates.isNotEmpty) {
      return _PictoWord(key: _keyFor(ref), story: story, token: token, onTap: () => _choosePicto(ref));
    }
    return _PlainWord(story: story, token: token);
  }
}

const _wordStyle = TextStyle(fontSize: 24, height: 1.3);

class _PlainWord extends StatelessWidget {
  const _PlainWord({required this.story, required this.token});
  final Story story;
  final Token token;

  @override
  Widget build(BuildContext context) {
    final id = token.characterId;
    final color = id == null ? null : characterColor(story.characterIndex(id));
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        token.text,
        style: _wordStyle.copyWith(
          color: color,
          fontWeight: color == null ? null : FontWeight.w600,
        ),
      ),
    );
  }
}

class _PronounChip extends StatelessWidget {
  const _PronounChip({super.key, required this.story, required this.token, required this.onTap});
  final Story story;
  final Token token;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final doubtful = token.needsCheck;
    final label = story.referenceLabel(token);
    final id = token.characterId;
    final color = doubtful
        ? checkColor
        : id != null
            ? characterColor(story.characterIndex(id))
            : thingColor;
    return Semantics(
      button: true,
      label: '${token.text}, désigne ${label ?? 'rien'}${doubtful ? ', à vérifier' : ''}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 2),
          decoration: BoxDecoration(
            color: doubtful ? checkColor.withValues(alpha: 0.15) : null,
            border: Border(bottom: BorderSide(color: color, width: 3)),
            borderRadius: doubtful ? BorderRadius.circular(8) : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(token.text, style: _wordStyle.copyWith(color: color, fontWeight: FontWeight.w700)),
              Text(
                doubtful ? '${label ?? '—'} ?' : (label ?? '—'),
                style: TextStyle(fontSize: 14, color: color, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.pronouns, required this.pictos, this.onNext, this.onRead});
  final int pronouns;
  final int pictos;
  final VoidCallback? onNext;
  final VoidCallback? onRead;

  @override
  Widget build(BuildContext context) {
    final done = pronouns + pictos == 0;
    return Container(
      width: double.infinity,
      color: done ? Colors.green.withValues(alpha: 0.15) : checkColor.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Row(
        children: [
          Icon(done ? Icons.check_circle : Icons.help, color: done ? Colors.green : checkColor),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              done
                  ? 'Tout est vérifié. Touchez un mot pour le changer.'
                  : 'À vérifier : ${remainingLabel(pronouns, pictos)}. '
                      'Touchez un mot surligné pour choisir.',
              style: const TextStyle(fontSize: 16),
            ),
          ),
          if (onNext != null)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: checkColor),
              onPressed: onNext,
              child: const Text('Vérifier le suivant'),
            ),
          if (onRead != null)
            FilledButton.icon(
              onPressed: onRead,
              icon: const Icon(Icons.menu_book),
              label: const Text('Lire avec l\'enfant'),
            ),
        ],
      ),
    );
  }
}

/// « 2 pronoms et 5 pictogrammes ».
String remainingLabel(int pronouns, int pictos) {
  String plural(int n, String word) => '$n $word${n > 1 ? 's' : ''}';
  return [
    if (pronouns > 0) plural(pronouns, 'pronom'),
    if (pictos > 0) plural(pictos, 'pictogramme'),
  ].join(' et ');
}

/// Un mot avec son pictogramme. Encadré en orange si le pictogramme est douteux.
class _PictoWord extends StatelessWidget {
  const _PictoWord({super.key, required this.story, required this.token, required this.onTap});
  final Story story;
  final Token token;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final doubtful = token.pictoNeedsCheck;
    final picto = token.pictogram;
    return Semantics(
      button: true,
      label: '${token.text}${doubtful ? ', pictogramme à vérifier' : ''}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
          decoration: doubtful
              ? BoxDecoration(
                  color: checkColor.withValues(alpha: 0.12),
                  border: Border.all(color: checkColor, width: 2),
                  borderRadius: BorderRadius.circular(8),
                )
              : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: picto == null
                    ? const Icon(Icons.image_not_supported_outlined, color: Colors.grey)
                    : Opacity(opacity: doubtful ? 0.6 : 1, child: PictoImage(picto, size: 48)),
              ),
              Text(token.text, style: _wordStyle.copyWith(color: doubtful ? checkColor : null)),
              if (picto != null && !picto.isArasaac)
                const Text('autre banque', style: TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }
}

class _PictoChoice {
  const _PictoChoice(this.value);
  final Pictogram? value;
}

class _PictoSheet extends StatelessWidget {
  const _PictoSheet({required this.token, required this.sentence, required this.options});
  final Token token;
  final String sentence;
  final List<Pictogram> options;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Quel pictogramme pour « ${token.text} » ?', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(sentence, style: const TextStyle(fontSize: 16, fontStyle: FontStyle.italic)),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final p in options)
                  _PictoOption(
                    pictogram: p,
                    proposed: p.id == token.pictogram?.id,
                    onPressed: () => Navigator.pop(context, _PictoChoice(p)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              onPressed: () => Navigator.pop(context, const _PictoChoice(null)),
              child: const Text('Aucun pictogramme pour ce mot', style: TextStyle(fontSize: 18)),
            ),
          ],
        ),
      ),
    );
  }
}

class _PictoOption extends StatelessWidget {
  const _PictoOption({required this.pictogram, required this.proposed, required this.onPressed});
  final Pictogram pictogram;
  final bool proposed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final keywords = pictogram.keywords.take(2).join(', ');
    final bank = pictogram.isArasaac ? '' : ', banque ${pictogram.credit}';
    return Semantics(
      button: true,
      label: '$keywords$bank${proposed ? ', proposé' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 132,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            border: Border.all(color: proposed ? checkColor : Colors.grey.shade400, width: proposed ? 3 : 1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              PictoImage(pictogram, size: 110),
              const SizedBox(height: 4),
              Text(keywords, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
              if (!pictogram.isArasaac)
                Text(pictogram.credit, style: const TextStyle(color: Colors.grey, fontSize: 12)),
              if (proposed) Text('proposé', style: TextStyle(color: checkColor, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.story});
  final Story story;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Personnages :', style: TextStyle(fontSize: 16)),
          for (var i = 0; i < story.characters.length; i++)
            Chip(
              label: Text(story.characters[i].name, style: const TextStyle(color: Colors.white)),
              backgroundColor: characterColor(i),
              side: BorderSide.none,
            ),
        ],
      ),
    );
  }
}

class _Choice {
  const _Choice(this.value);
  final String? value;
}

class _ChoiceSheet extends StatelessWidget {
  const _ChoiceSheet({
    required this.story,
    required this.token,
    required this.sentence,
    required this.options,
    required this.current,
  });

  final Story story;
  final Token token;
  final String sentence;
  final List<String> options;
  final String? current;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Que désigne « ${token.text} » ?', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(sentence, style: const TextStyle(fontSize: 16, fontStyle: FontStyle.italic)),
            const SizedBox(height: 16),
            for (final option in options)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _OptionButton(
                  label: story.optionLabel(option),
                  color: story.character(option) != null
                      ? characterColor(story.characterIndex(option))
                      : thingColor,
                  proposed: option == current,
                  onPressed: () => Navigator.pop(context, _Choice(option)),
                ),
              ),
            _OptionButton(
              label: 'Aucun de ceux-là',
              color: Colors.blueGrey,
              proposed: current == null,
              onPressed: () => Navigator.pop(context, const _Choice(null)),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.label, required this.color, required this.proposed, required this.onPressed});
  final String label;
  final Color color;
  final bool proposed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        side: BorderSide(color: color, width: proposed ? 3 : 1.5),
        foregroundColor: color,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
      onPressed: onPressed,
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600))),
          if (proposed) const Text('proposé', style: TextStyle(fontSize: 14)),
        ],
      ),
    );
  }
}
