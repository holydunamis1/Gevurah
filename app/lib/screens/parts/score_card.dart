import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/fight_provider.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../utils/formatters.dart';

/// The score after each round, "You N - Foe N", and the final line. Used in the
/// corner (rounds so far) and on the result (every round and the decision).
class ScoreCard extends StatelessWidget {
  const ScoreCard({super.key, required this.rows, this.finalRow, required this.youLabel, required this.foeLabel, required this.locale, this.decision});

  /// The rounds that have ended, in order.
  final List<RoundCard> rows;

  /// The final score, drawn in bold on the last line.
  final RoundCard? finalRow;
  final String youLabel;
  final String foeLabel;
  final String locale;

  /// A line under the card, such as "You won on points".
  final String? decision;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppTheme theme = AppTheme.of(context);
    Widget line(String label, RoundCard c, {bool bold = false}) {
      final TextStyle style = bold ? theme.text.callout.copyWith(fontWeight: FontWeight.w800) : theme.text.callout;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: <Widget>[
            Expanded(child: Text(label, style: style)),
            Text('$youLabel ${formatNumber(c.you, locale)} - $foeLabel ${formatNumber(c.foe, locale)}', style: style),
          ],
        ),
      );
    }

    return Semantics(
      container: true,
      label: l.scorecardTitle,
      child: DecoratedBox(
        decoration: BoxDecoration(color: theme.palette.bgSecondary, borderRadius: BorderRadius.circular(Radii.chip), border: Border.all(color: theme.palette.hairline, width: Strokes.hairline)),
        child: Padding(
          padding: const EdgeInsets.all(Sp.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(l.scorecardTitle, style: theme.text.footnote.copyWith(color: theme.palette.textSecondary)),
              const SizedBox(height: Sp.xs),
              for (final RoundCard c in rows) line(l.scorecardRound(c.round), c),
              if (finalRow != null) line(l.scorecardFinal, finalRow!, bold: true),
              if (decision != null) ...<Widget>[
                const SizedBox(height: Sp.xs),
                Text(decision!, style: theme.text.callout.copyWith(fontWeight: FontWeight.w800)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
