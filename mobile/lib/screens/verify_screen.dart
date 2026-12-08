import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import '../words.dart';

/// Écran de l'enseignant : tous les pronoms de l'histoire sont affichés avec
/// ce qu'ils désignent. Ceux dont l'application n'est pas sûre sont surlignés
/// en orange ; un appui ouvre les choix, un second appui corrige.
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
      appBar: AppBar(title: Text(story.title)),
      body: Column(
        children: [
          _StatusBar(
            remaining: toCheck.length,
            total: story.pronouns.length,
            onNext: toCheck.isEmpty ? null : () => _choose(toCheck.first),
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
          child: story.tokenAt(refs[k]).isPronoun
              ? _PronounChip(
                  key: _keyFor(refs[k]),
                  story: story,
                  token: story.tokenAt(refs[k]),
                  onTap: () => _choose(refs[k]),
                )
              : _PlainWord(story: story, token: story.tokenAt(refs[k])),
        ),
    ];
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
  const _StatusBar({required this.remaining, required this.total, this.onNext, this.onRead});
  final int remaining;
  final int total;
  final VoidCallback? onNext;
  final VoidCallback? onRead;

  @override
  Widget build(BuildContext context) {
    final done = remaining == 0;
    return Container(
      width: double.infinity,
      color: done ? const Color(0xFFE8F5E9) : checkColor.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Row(
        children: [
          Icon(done ? Icons.check_circle : Icons.help, color: done ? Colors.green : checkColor),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              done
                  ? 'Tous les pronoms sont vérifiés. Touchez un mot souligné pour le changer.'
                  : '$remaining pronom${remaining > 1 ? 's' : ''} à vérifier sur $total. '
                      'Touchez un mot pour choisir ce qu\'il désigne.',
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
