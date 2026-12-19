import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/app_providers.dart';
import '../../providers/app_scope.dart';
import '../../providers/rewards_provider.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_row.dart';

/// One opt-in rewarded-ad offer: a row marked with a play symbol (or "Held ×n"), hidden when no ad is ready
/// (or ads are off). Tapping runs [run]; [onEarned] fires only when the reward
/// was earned. A closed or failed ad grants nothing and shows a short line.
/// Marks a row whose tap plays a short video (no word, so it reads the same in every language).
const String rewardPlayGlyph = '\u25B6\uFE0E';

/// A one-line explanation under a boost row.
class BoostNote extends StatelessWidget {
  const BoostNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final AppTheme theme = AppTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.sm),
      child: Text(text, style: theme.text.footnote.copyWith(color: theme.palette.textSecondary)),
    );
  }
}

class RewardOffer extends StatefulWidget {
  const RewardOffer({super.key, required this.label, required this.icon, required this.run, this.onEarned, this.enabled = true, this.doneLabel, this.held = 0, this.description});

  final String label;
  final IconData icon;

  /// Shows the ad and reports how it ended (often `rewards.watch`).
  final Future<RewardResult> Function() run;
  final VoidCallback? onEarned;

  /// False hides the offer (nothing to reward right now).
  final bool enabled;

  /// A line shown in place of the row once the reward was earned.
  final String? doneLabel;

  /// How many of this boost the player already holds; shown as "Held ×n" in place of the play symbol.
  final int held;

  /// One line under the row saying what the reward does.
  final String? description;

  @override
  State<RewardOffer> createState() => _RewardOfferState();
}

class _RewardOfferState extends State<RewardOffer> {
  bool _working = false;
  RewardResult? _last;
  bool _earned = false;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    // While no ad is loaded the row says so, and flips to ready by itself.
    _wait = Timer.periodic(const Duration(seconds: 1), (Timer _) {
      if (!mounted) {
        return;
      }
      final AppProviders app = AppScope.of(context);
      if (!app.rewards.offered && app.ads.rewardedAllowed) {
        app.ads.preloadRewarded();
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  Future<void> _tap() async {
    if (_working) {
      return;
    }
    setState(() {
      _working = true;
      _last = null;
    });
    RewardResult result = RewardResult.notEarned;
    try {
      result = await widget.run();
    } on Object {
      result = RewardResult.notEarned;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _working = false;
      _last = result == RewardResult.earned ? null : result;
      _earned = result == RewardResult.earned;
    });
    if (result == RewardResult.earned) {
      widget.onEarned?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppTheme theme = AppTheme.of(context);
    final RewardsProvider rewards = AppScope.of(context).rewards;
    if (_earned && widget.doneLabel != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
        child: Text(widget.doneLabel!, style: theme.text.callout),
      );
    }
    if (!widget.enabled) {
      return const SizedBox.shrink();
    }
    if (!rewards.offered && _last == null && !_working) {
      // Ads off or no consent: nothing to show. Otherwise the ad is on its way.
      if (!AppScope.of(context).ads.rewardedAllowed) {
        return const SizedBox.shrink();
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppRow(label: widget.label, leadingIcon: widget.icon, value: l.boostsWaiting, showChevron: false),
          if (widget.description != null) BoostNote(widget.description!),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppRow(label: widget.label, leadingIcon: widget.icon, value: widget.held > 0 ? l.boostHeld(widget.held) : rewardPlayGlyph, showChevron: false, onPressed: _working ? null : _tap),
        if (widget.description != null) BoostNote(widget.description!),
        if (_last != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.sm),
            child: Text(
              _last == RewardResult.unavailable ? l.rewardUnavailable : l.rewardNotEarned,
              style: theme.text.footnote.copyWith(color: theme.palette.textSecondary),
            ),
          ),
      ],
    );
  }
}
