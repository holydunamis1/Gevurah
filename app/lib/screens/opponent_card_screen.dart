import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/catalog/card_catalog.dart';
import '../core/catalog/struggle_catalog.dart';
import '../core/catalog/training_lessons.dart';
import '../core/logic/profile_rules.dart';
import '../core/logic/progression_rules.dart';
import '../core/models/daily_challenge.dart';
import '../core/models/fight_config.dart';
import '../core/models/loadout.dart';
import '../core/models/struggle_def.dart';
import '../core/models/verse_card_def.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../providers/app_providers.dart';
import '../providers/app_scope.dart';
import '../theme/app_theme.dart';
import '../theme/icon_aliases.dart';
import '../theme/tokens.dart';
import '../widgets/app_row.dart';
import '../widgets/nav_bar.dart';
import '../widgets/primary_button.dart';
import '../widgets/screen_frame.dart';
import '../widgets/section_header.dart';
import 'parts/app_ad_slot.dart';
import 'parts/reward_offer.dart';
import 'parts/verse_block.dart';

/// Who the player is about to face: its name, its tell, a verse, and the
/// equipped cards. Starting the bout configures the fight provider and then
/// calls [onStart].
class OpponentCardScreen extends StatefulWidget {
  const OpponentCardScreen({
    super.key,
    required this.struggleId,
    required this.mode,
    required this.onStart,
    required this.onChangeCards,
    required this.onBack,
    this.onHowToPlay,
    this.daily,
    this.lesson,
    this.difficulty = Difficulty.standard,
  });

  final String struggleId;
  final FightMode mode;
  final DailyChallenge? daily;

  /// Set when the card opens a Training lesson: the lesson's goal is shown and the boosts and
  /// cards are left out, because a lesson is the same fixed bout for everyone.
  final TrainingLesson? lesson;
  final Difficulty difficulty;
  final VoidCallback onStart;
  final VoidCallback onChangeCards;
  final VoidCallback onBack;

  /// Opens How to play; offered until the player has fought a first bout.
  final VoidCallback? onHowToPlay;

  @override
  State<OpponentCardScreen> createState() => _OpponentCardScreenState();
}

class _OpponentCardScreenState extends State<OpponentCardScreen> {
  Timer? _adTick;

  @override
  void initState() {
    super.initState();
    // Keep a rewarded ad loading so the boost offer is there when the player looks.
    _adTick = Timer.periodic(const Duration(seconds: 1), (Timer _) {
      if (mounted) {
        AppScope.of(context).ads.preloadRewarded();
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _adTick?.cancel();
    super.dispose();
  }

  String get struggleId => widget.struggleId;
  FightMode get mode => widget.mode;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppProviders app = AppScope.of(context);
    final AppTheme theme = AppTheme.of(context);
    final StruggleDef? def = StruggleCatalog.byId(struggleId);
    final String name = def == null ? struggleId : l.struggleName(struggleId);
    return ScreenFrame(
      navBar: NavBar(title: name, onBack: widget.onBack, backLabel: l.commonBack),
      adSlot: const AppAdSlot(),
      child: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[app.loadout, app.progress]),
        builder: (BuildContext context, Widget? _) {
          final Loadout loadout = app.loadout.value.loadout;
          final bool canFight = def != null && ProgressionRules.canFight(app.progress.value.progress, mode, struggleId);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(Sp.lg),
                  children: <Widget>[
              if (widget.onHowToPlay != null && app.progress.value.progress.bouts.isEmpty) AppRow(label: l.howToOpen, leadingIcon: AppIcons.help, onPressed: widget.onHowToPlay),
              if (def != null && def.track == StruggleTrack.career) Text(l.tierLabel(def.tier), style: theme.text.footnote.copyWith(color: theme.palette.textSecondary)),
              if (def != null) ...<Widget>[
                const SizedBox(height: Sp.sm),
                Text(l.struggleTell(struggleId), style: theme.text.body),
              ],
              if (widget.lesson != null) ...<Widget>[
                const SizedBox(height: Sp.md),
                SectionHeader(l.lessonTitle(widget.lesson!.id)),
                Text(l.lessonGoal(widget.lesson!), style: theme.text.body),
              ],
              const SizedBox(height: Sp.lg),
              SectionHeader(l.opponentVerse),
              VerseBlock(load: (verses) => verses.preBout(struggleId)),
              // A boost banked here is ready to switch on before the bell. Not in Daily (the same
              // bout for everyone).
              if (mode != FightMode.daily && widget.lesson == null) ...<Widget>[
                SectionHeader(l.boostsSectionTitle),
                for (final (String, String, IconData, String) b in <(String, String, IconData, String)>[
                  ('wind', l.fightSecondWind, AppIcons.guard, l.boostDescWind),
                  ('glove', l.fightGloveTrial, AppIcons.fight, l.boostDescGlove),
                  ('star', l.fightStarChance, AppIcons.star, l.boostDescStar),
                  ('head', l.fightHeadStart, AppIcons.endurance, l.boostDescHead),
                ])
                  RewardOffer(
                    key: ValueKey<String>('offer-${b.$1}'),
                    label: b.$2,
                    icon: b.$3,
                    description: b.$4,
                    held: app.progress.progress.boostCount(b.$1),
                    run: app.rewards.watch,
                    onEarned: () => unawaited(app.progress.addBoost(b.$1)),
                    doneLabel: l.boostsEarned,
                    enabled: app.progress.value.progress.boostCount(b.$1) < ProfileRules.boostCap,
                  ),
              ],
              if (widget.lesson == null) ...<Widget>[
                SectionHeader(l.opponentCards),
                if (loadout.cardIds.isEmpty) Text(l.opponentNoCards, style: theme.text.callout.copyWith(color: theme.palette.textSecondary)),
                for (final String id in loadout.cardIds) _cardRow(l, id),
                AppRow(label: l.opponentStance(l.stanceName(loadout.stance)), leadingIcon: AppIcons.guard, showChevron: false),
                AppRow(label: l.opponentChange, onPressed: widget.onChangeCards),
              ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.lg, Sp.lg),
                child: PrimaryButton(label: l.opponentStart, icon: AppIcons.fight, onPressed: canFight ? widget.onStart : null),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _cardRow(AppLocalizations l, String id) {
    final VerseCardDef? c = CardCatalog.byId(id);
    if (c == null) {
      return const SizedBox.shrink();
    }
    return AppRow(label: l.cardTypeName(c.type), value: l.reference(c.ref), showChevron: false);
  }
}
