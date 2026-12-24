import 'package:flutter/widgets.dart';

import '../../core/commentary/commentary.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// The words of a commentary line, in the app language.
String commentaryText(AppLocalizations l, CommentaryLine line) {
  switch (line.moment) {
      case CommentaryMoment.roundStart:
        return line.variant == 0 ? l.commentaryRoundStart0 : l.commentaryRoundStart1;
      case CommentaryMoment.windUp:
        return line.variant == 0 ? l.commentaryWindUp0 : l.commentaryWindUp1;
      case CommentaryMoment.perfectBlock:
        return line.variant == 0 ? l.commentaryPerfectBlock0 : l.commentaryPerfectBlock1;
      case CommentaryMoment.combo:
        return line.variant == 0 ? l.commentaryCombo0 : l.commentaryCombo1;
      case CommentaryMoment.superPunch:
        return line.variant == 0 ? l.commentarySuperPunch0 : l.commentarySuperPunch1;
      case CommentaryMoment.hurt:
        return line.variant == 0 ? l.commentaryHurt0 : l.commentaryHurt1;
      case CommentaryMoment.weightThree:
        return line.variant == 0 ? l.commentaryWeightThree0 : l.commentaryWeightThree1;
      case CommentaryMoment.weightHalf:
        return line.variant == 0 ? l.commentaryWeightHalf0 : l.commentaryWeightHalf1;
      case CommentaryMoment.weightQuarter:
        return line.variant == 0 ? l.commentaryWeightQuarter0 : l.commentaryWeightQuarter1;
      case CommentaryMoment.uppercutLanded:
        return line.variant == 0 ? l.commentaryUppercutLanded0 : l.commentaryUppercutLanded1;
      case CommentaryMoment.blocked:
        return line.variant == 0 ? l.commentaryBlocked0 : l.commentaryBlocked1;
      case CommentaryMoment.lastSeconds:
        return line.variant == 0 ? l.commentaryLastSeconds0 : l.commentaryLastSeconds1;
      case CommentaryMoment.foeDown:
        return line.variant == 0 ? l.commentaryFoeDown0 : l.commentaryFoeDown1;
      case CommentaryMoment.playerDown:
        return line.variant == 0 ? l.commentaryPlayerDown0 : l.commentaryPlayerDown1;
      case CommentaryMoment.getUp:
        return line.variant == 0 ? l.commentaryGetUp0 : l.commentaryGetUp1;
      case CommentaryMoment.roundEnd:
        return line.variant == 0 ? l.commentaryRoundEnd0 : l.commentaryRoundEnd1;
      case CommentaryMoment.win:
        return line.variant == 0 ? l.commentaryWin0 : l.commentaryWin1;
      case CommentaryMoment.loss:
        return line.variant == 0 ? l.commentaryLoss0 : l.commentaryLoss1;
  }
}

/// The text-to-speech language tag for an app language. The voice must exist on
/// the phone; when it does not, the line is shown as a caption only.
String speechTag(Locale locale) {
  switch (locale.languageCode) {
    case 'en':
      return 'en-US';
    case 'es':
      return 'es-ES';
    case 'fr':
      return 'fr-FR';
    case 'de':
      return 'de-DE';
    case 'pt':
      return 'pt-BR';
    case 'ar':
      return 'ar';
    case 'he':
      return 'he-IL';
    case 'hi':
      return 'hi-IN';
    case 'ja':
      return 'ja-JP';
    case 'ko':
      return 'ko-KR';
    case 'zh':
      return 'zh-CN';
  }
  return locale.toLanguageTag();
}

/// The line being called, shown as a small caption near the bottom of the ring.
class CommentaryCaption extends StatelessWidget {
  const CommentaryCaption({required this.text, super.key});

  final ValueNotifier<String?> text;

  @override
  Widget build(BuildContext context) {
    final AppTheme theme = AppTheme.of(context);
    return IgnorePointer(
      child: ValueListenableBuilder<String?>(
        valueListenable: text,
        builder: (BuildContext context, String? value, Widget? _) {
          if (value == null) {
            return const SizedBox.shrink();
          }
          return Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: Sp.xxl),
              child: DecoratedBox(
                decoration: BoxDecoration(color: const Color(0xAA000000), borderRadius: BorderRadius.circular(Radii.chip)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
                  child: Text(value, textAlign: TextAlign.center, style: theme.text.title2.copyWith(color: const Color(0xFFFFFFFF))),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
