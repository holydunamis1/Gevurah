import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/logic/profile_rules.dart';
import '../l10n/app_localizations.dart';
import '../providers/app_providers.dart';
import '../providers/app_scope.dart';
import '../providers/rewards_provider.dart';
import '../theme/app_theme.dart';
import '../theme/icon_aliases.dart';
import '../theme/tokens.dart';
import '../widgets/app_row.dart';
import '../widgets/nav_bar.dart';
import '../widgets/screen_frame.dart';
import 'parts/app_ad_slot.dart';
import 'parts/reward_offer.dart';

/// Every rewarded offer in one place (Settings > Free boosts). Each row shows
/// whether an ad is ready; a watched boost is kept for the next bout, a chest
/// or restored day is granted at once. Always the player's choice.
class BoostsScreen extends StatefulWidget {
  const BoostsScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  State<BoostsScreen> createState() => _BoostsScreenState();
}

class _BoostsScreenState extends State<BoostsScreen> {
  Timer? _tick;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (Timer _) {
      if (mounted) {
        AppScope.of(context).ads.preloadRewarded();
        setState(() {});
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).ads.preloadRewarded();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _watch(AppProviders app, VoidCallback onEarned, Future<RewardResult> Function()? run) async {
    if (_working) {
      return;
    }
    setState(() => _working = true);
    RewardResult result = RewardResult.notEarned;
    try {
      result = await (run ?? app.rewards.watch)();
    } on Object {
      result = RewardResult.notEarned;
    }
    if (!mounted) {
      return;
    }
    if (result == RewardResult.earned) {
      onEarned();
    }
    setState(() => _working = false);
  }

  Widget _row(AppLocalizations l, AppProviders app, {required String label, required IconData icon, required VoidCallback onEarned, Future<RewardResult> Function()? run, String? boost, String? note}) {
    final bool ready = app.rewards.available;
    final int held = boost == null ? 0 : app.progress.progress.boostCount(boost);
    final bool full = boost != null && held >= ProfileRules.boostCap;
    final String count = boost == null ? '' : ' · $held/${ProfileRules.boostCap}';
    final String value = full ? '${l.boostsFull}$count' : (ready ? (held > 0 ? l.boostHeld(held) : rewardPlayGlyph) : '${l.boostsWaiting}$count');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppRow(
          label: label,
          leadingIcon: icon,
          value: value,
          showChevron: false,
          onPressed: full || !ready || _working ? null : () => unawaited(_watch(app, onEarned, run)),
        ),
        if (note != null) BoostNote(note),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppProviders app = AppScope.of(context);
    final AppTheme theme = AppTheme.of(context);
    final DateTime now = app.fight.clock.now();
    final bool chest = ProfileRules.bonusReady(app.progress.value.progress, now);
    final bool restore = app.rewards.restorableDay != null;
    return ScreenFrame(
      navBar: NavBar(title: l.settingsBoosts, onBack: widget.onBack, backLabel: l.commonBack),
      adSlot: const AppAdSlot(),
      child: ListView(
        padding: const EdgeInsets.all(Sp.lg),
        children: <Widget>[
          Text(l.boostsIntro, style: theme.text.callout.copyWith(color: theme.palette.textSecondary)),
          const SizedBox(height: Sp.lg),
          _row(l, app, label: l.fightSecondWind, icon: AppIcons.guard, boost: 'wind', note: l.boostDescWind, onEarned: () => unawaited(app.progress.addBoost('wind'))),
          _row(l, app, label: l.fightGloveTrial, icon: AppIcons.fight, boost: 'glove', note: l.boostDescGlove, onEarned: () => unawaited(app.progress.addBoost('glove'))),
          _row(l, app, label: l.fightStarChance, icon: AppIcons.star, boost: 'star', note: l.boostDescStar, onEarned: () => unawaited(app.progress.addBoost('star'))),
          _row(l, app, label: l.fightHeadStart, icon: AppIcons.endurance, boost: 'head', note: l.boostDescHead, onEarned: () => unawaited(app.progress.addBoost('head'))),
          _row(l, app, label: l.fightRevive, icon: AppIcons.retry, boost: 'revive', note: l.boostDescRevive, onEarned: () => unawaited(app.progress.addBoost('revive'))),
          if (chest) _row(l, app, label: l.rewardBonusChest, icon: AppIcons.star, onEarned: () => unawaited(app.progress.openBonusChest(now))),
          if (restore) _row(l, app, label: l.rewardRestore, icon: AppIcons.daily, onEarned: () {}, run: app.rewards.restoreDailyDay),
        ],
      ),
    );
  }
}
