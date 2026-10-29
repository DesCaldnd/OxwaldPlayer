import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';

/// Fast-scroll section of [text]: an upper-case Cyrillic (Ё → Е) or Latin
/// letter, otherwise `#`.
String indexLetter(String text) {
  final s = text.trimLeft();
  if (s.isEmpty) return '#';
  final c = s.runes.first;
  final upper = String.fromCharCode(c).toUpperCase();
  final u = upper.runes.first;
  if (u == 0x0401) return 'Е'; // Ё
  if (u >= 0x0410 && u <= 0x042F) return upper; // А–Я
  if (u >= 0x41 && u <= 0x5A) return upper; // A–Z
  return '#';
}

/// Vertical A–Z index on the right edge of the list (§3.3, design 00):
/// 10.5/600 `textTertiary` letters, current one in `accent`. Tapping or
/// dragging reports the letter under the finger.
class AlphabetIndex extends StatelessWidget {
  const AlphabetIndex({super.key, required this.letters, required this.current, required this.onLetter});

  /// Letters to show, top to bottom.
  final List<String> letters;

  /// Highlighted letter.
  final String? current;

  /// Called on tap/drag with the letter under the pointer.
  final ValueChanged<String> onLetter;

  static const double width = 24;
  static const double _gap = 3;
  static const double _top = 4;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final scaler = MediaQuery.textScalerOf(context);
    final style = AppTypography.micro;
    return LayoutBuilder(
      builder: (context, constraints) {
        final natural = scaler.scale(style.fontSize!) * 1.25 + _gap;
        final available = constraints.maxHeight - _top * 2;
        final slot = letters.isEmpty ? natural : (available / letters.length).clamp(1.0, natural);

        void hit(Offset local) {
          if (letters.isEmpty) return;
          final i = ((local.dy - _top) / slot).floor().clamp(0, letters.length - 1);
          onLetter(letters[i]);
        }

        return Semantics(
          container: true,
          label: context.l10n.musicAlphabetIndex,
          explicitChildNodes: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => hit(d.localPosition),
            onVerticalDragStart: (d) => hit(d.localPosition),
            onVerticalDragUpdate: (d) => hit(d.localPosition),
            child: SizedBox(
              width: width,
              height: constraints.maxHeight,
              child: Padding(
                padding: const EdgeInsets.only(top: _top),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final letter in letters)
                      Semantics(
                        button: true,
                        selected: letter == current,
                        label: letter,
                        onTap: () => onLetter(letter),
                        excludeSemantics: true,
                        child: SizedBox(
                          height: slot,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              letter,
                              style: style.copyWith(color: letter == current ? t.accent : t.textTertiary),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
