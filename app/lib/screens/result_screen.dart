import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/catalog/card_catalog.dart';
import '../core/models/curated_verse.dart';
import '../core/models/fight_config.dart';
import '../core/models/fight_state.dart';
import '../core/models/verse_card_def.dart';
import '../game/tuning.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../providers/app_providers.dart';
import '../providers/app_scope.dart';
import '../providers/fight_provider.dart';
import '../providers/reminder_provider.dart';
import '../theme/app_theme.dart';
import '../theme/icon_aliases.dart';
import '../theme/tokens.dart';
import '../widgets/app_row.dart';
import '../widgets/primary_button.dart';
import '../widgets/screen_frame.dart';
import '../widgets/star_row.dart';
import 'parts/app_ad_slot.dart';
import 'parts/reward_offer.dart';
import 'parts/score_card.dart';
import 'parts/verse_block.dart';

/// The end of a bout: the outcome, stars, a verse, any card or achievements
/// earned. Opening it records the bout once and, at this natural pause, offers
/// the ad provider a chance to show an interstitial.
class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key, required this.onContinue, required this.onTryAgain, required this.onHome, this.onRetry});

  final VoidCallback onContinue;
  final VoidCallback onTryAgain;
  final VoidCallback onHome;

  /// Called after a rewarded retry has started a fresh bout; the caller opens the fight.
  final VoidCallback? onRetry;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

enum _ReminderStep { offer, done, denied, dismissed }

class _ResultScreenState extends State<ResultScreen> {
  Future<FightFinish?>? _finish;
  Timer? _adTimer;
  bool _doubled = false;

  /// The one "Remind me to play daily?" offer, shown at most once ever.
  bool _offerReminder = false;
  _ReminderStep _reminderStep = _ReminderStep.offer;

  /// The Double reward: after a win that earned XP, once per bout.
  bool _canDouble(FightFinish f, bool won) =>
      won && !_doubled && f.view.config.mode != FightMode.endurance && f.view.config.mode != FightMode.daily && f.view.config.mode != FightMode.training && (f.applied?.xpGained ?? 0) > 0;

  Future<void> _double(AppProviders app, FightFinish f) async {
    await app.progress.grantXp(f.applied!.xpGained);
    if (mounted) {
      setState(() => _doubled = true);
    }
  }

  @override
  void dispose() {
    _adTimer?.cancel();
    super.dispose();
  }

  Future<FightFinish?> _run(AppProviders app) async {
    final FightFinish? done;
    try {
      done = await app.fight.finish();
    } on Object catch (e, st) {
      debugPrint('GevurahResult: finish failed: $e\n$st');
      rethrow;
    }
    debugPrint('GevurahResult: finish -> ${done == null ? 'null' : 'ok'}');
    if (done != null) {
      final bool won = done.view.config.mode == FightMode.endurance || done.view.won;
      unawaited(app.audio?.play(won ? GameTuning.soundWin : GameTuning.soundLose));
      // At most one interruption: the store's rating prompt wins over the
      // interstitial, and either one keeps the reminder offer for another time.
      // The result is on screen first; neither can hold it back.
      final bool wonFight = done.view.config.mode != FightMode.endurance && done.view.won;
      final bool rate = app.engagement.ratingDue(won: wonFight, stars: done.view.stars, progress: app.progress.value.progress);
      if (rate) {
        _adTimer = Timer(const Duration(milliseconds: 1200), () => unawaited(app.engagement.askRating()));
      } else {
        _adTimer = Timer(const Duration(milliseconds: 600), () => unawaited(app.ads.maybeShowInterstitial()));
        if (wonFight && app.engagement.reminderOfferDue(app.progress.value.progress)) {
          _offerReminder = true;
          unawaited(app.engagement.markReminderOffered());
        }
      }
    }
    return done;
  }

  Future<void> _remind(AppProviders app, AppLocalizations l) async {
    final ReminderStatus status = await app.reminder.setEnabled(true, title: l.reminderTitle, body: l.reminderBody);
    if (mounted) {
      setState(() => _reminderStep = status == ReminderStatus.permissionDenied ? _ReminderStep.denied : _ReminderStep.done);
    }
  }

  /// One earned retry after a loss, in the modes with a fresh seed. Never for
  /// the Daily Bout (same for everyone), Endurance or Training.
  bool _canRetry(FightFinish f, bool won) {
    final FightConfig c = f.view.config;
    final bool mode = c.mode == FightMode.journey || c.mode == FightMode.trials || c.mode == FightMode.sparring;
    return widget.onRetry != null && !won && mode && !c.isRetry;
  }

  void _retry(AppProviders app, FightConfig c) {
    final int seed = app.fight.clock.now().millisecondsSinceEpoch & 0x7fffffff;
    final bool started = app.fight.start(c.copyWith(seed: seed, isRetry: true, extraBreath: 0, extraStamina: 0));
    if (started) {
      widget.onRetry!();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppProviders app = AppScope.of(context);
    final AppTheme theme = AppTheme.of(context);
    final Future<FightFinish?> future = _finish ??= _run(app);
    return ScreenFrame(
      navBar: const SizedBox.shrink(),
      adSlot: const AppAdSlot(),
      child: FutureBuilder<FightFinish?>(
        future: future,
        builder: (BuildContext context, AsyncSnapshot<FightFinish?> snapshot) {
          final FightFinish? f = snapshot.data;
          if (f == null) {
            return const SizedBox.shrink();
          }
          final bool endurance = f.view.config.mode == FightMode.endurance;
          final bool won = endurance || f.view.won;
          final String? cardId = f.applied?.newCardId;
          final VerseCardDef? card = cardId == null ? null : CardCatalog.byId(cardId);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(Sp.lg),
                  children: <Widget>[
              Text(endurance ? l.enduranceResult(f.view.history.length) : (won ? l.resultWon : l.resultLost), style: theme.text.display),
              const SizedBox(height: Sp.sm),
              Text(l.struggleName(f.view.struggle.id), style: theme.text.callout.copyWith(color: theme.palette.textSecondary)),
              const SizedBox(height: Sp.md),
              if (endurance && f.applied != null) ...<Widget>[
                Text(l.enduranceBest(f.applied!.after.enduranceBest), style: theme.text.title2),
                if (f.applied!.after.enduranceBest > f.applied!.before.enduranceBest) Text(l.enduranceNewBest, style: theme.text.callout),
              ] else if (won)
                StarRow(stars: f.view.stars, label: l.resultStars(f.view.stars)),
              if (!endurance && (f.applied?.xpGained ?? 0) > 0) ...<Widget>[
                const SizedBox(height: Sp.sm),
                Text(l.resultXp((f.applied!.xpGained * (_doubled ? 2 : 1))), style: theme.text.title2),
                if (f.applied!.levelAfter > f.applied!.levelBefore) Text(l.resultLevelUp(f.applied!.levelAfter), style: theme.text.callout.copyWith(fontWeight: FontWeight.w800)),
              ],
              if (!endurance && f.view.config.easy && f.finalCard != null) ...<Widget>[
                const SizedBox(height: Sp.lg),
                ScoreCard(
                  rows: f.roundCards,
                  finalRow: f.finalCard,
                  youLabel: l.fightScoreYou,
                  foeLabel: l.fightScoreFoe,
                  locale: app.locale.value,
                  decision: switch (f.view.state.end) {
                    FightEnd.decisionWon => l.scorecardDecisionWon,
                    FightEnd.decisionLost => l.scorecardDecisionLost,
                    _ => null,
                  },
                ),
              ],
              if (_offerReminder && _reminderStep != _ReminderStep.dismissed) ...<Widget>[
                const SizedBox(height: Sp.lg),
                switch (_reminderStep) {
                  _ReminderStep.offer => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(l.reminderOfferTitle, style: theme.text.title2),
                        AppRow(label: l.reminderOfferYes, leadingIcon: AppIcons.notifications, onPressed: () => unawaited(_remind(app, l))),
                        AppRow(label: l.reminderOfferNo, showChevron: false, onPressed: () => setState(() => _reminderStep = _ReminderStep.dismissed)),
                      ],
                    ),
                  _ReminderStep.done => Text(l.reminderOfferDone, style: theme.text.callout),
                  _ => Text(l.reminderDenied, style: theme.text.callout),
                },
              ],
              const SizedBox(height: Sp.lg),
              VerseBlock(load: (verses) => verses.forMoment(won ? VerseMoment.win : VerseMoment.loss, seed: f.view.config.seed)),
              if (card != null) ...<Widget>[
                const SizedBox(height: Sp.lg),
                AppRow(label: l.resultCard, value: '${l.cardTypeName(card.type)} · ${l.reference(card.ref)}', showChevron: false),
              ],
              if (f.newAchievements.isNotEmpty) ...<Widget>[
                const SizedBox(height: Sp.sm),
                Text(l.resultAchievements(f.newAchievements.length), style: theme.text.callout),
              ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.lg, Sp.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (_canDouble(f, won)) RewardOffer(label: l.rewardDouble, icon: AppIcons.star, run: app.rewards.watch, onEarned: () => _double(app, f)),
                    if (_canRetry(f, won)) RewardOffer(label: l.rewardRetry, icon: AppIcons.retry, run: app.rewards.watch, onEarned: () => _retry(app, f.view.config)),
                    if (won && !endurance && app.engagement.canShare)
                      AppRow(
                        label: l.resultShare,
                        leadingIcon: AppIcons.share,
                        onPressed: () => unawaited(app.engagement.shareText(l.shareWinText(l.struggleName(f.view.struggle.id), app.engagement.shareLink()))),
                      ),
                    PrimaryButton(label: l.resultContinue, onPressed: widget.onContinue),
                    AppRow(label: l.resultTryAgain, onPressed: widget.onTryAgain),
                    AppRow(label: l.resultHome, onPressed: widget.onHome),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
