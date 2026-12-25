import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/catalog/training_lessons.dart';
import '../core/commentary/commentary.dart';
import '../core/input/one_tap_strategy.dart';
import '../core/input/tap_swipe_strategy.dart';
import '../core/logic/profile_rules.dart';
import '../core/models/fight_config.dart';
import '../core/models/exchange_outcome.dart';
import '../core/models/exchange_record.dart';
import '../core/models/fight_state.dart';
import '../core/models/move_def.dart';
import '../core/models/player_state.dart';
import '../core/models/settings_model.dart';
import '../core/ports/speech_port.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../game/look_mapper.dart';
import '../game/tuning.dart';
import '../providers/rewards_provider.dart';
import '../game/boxing_game.dart';
import '../game/fight_arena.dart';
import '../game/stage3d.dart' show kRender3d;
import '../game/fight_controller.dart';
import '../game/hud/fight_hud.dart';
import '../providers/app_providers.dart';
import '../providers/app_scope.dart';
import '../providers/fight_provider.dart';
import '../theme/app_theme.dart';
import '../theme/icon_aliases.dart';
import '../theme/tokens.dart';
import '../widgets/primary_button.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_row.dart';
import '../widgets/bottom_sheet.dart';
import 'corner_screen.dart';
import 'parts/commentary_lines.dart';
import 'parts/fight_hints.dart';
import 'parts/lesson_parts.dart';
import 'parts/reward_offer.dart';
import 'parts/score_card.dart';
import 'ten_count_screen.dart';

/// The bout. The arena runs the fight; the corner and the ten-count appear
/// over it as pauses; the pause sheet offers Resume or Leave. Scripture only
/// ever appears in those pauses, never over live action.
class FightScreen extends StatefulWidget {
  const FightScreen({
    super.key,
    required this.onFinished,
    required this.onLeave,
    this.lesson,
    this.setOrientations = SystemChrome.setPreferredOrientations,
  });

  /// Asks the device to hold these orientations. The fight is landscape; the
  /// rest of the app is portrait. Replaceable for tests.
  final Future<void> Function(List<DeviceOrientation> orientations) setOrientations;

  /// The fight is played in landscape.
  static const List<DeviceOrientation> fightOrientations = bool.fromEnvironment('PORTRAIT_FIGHT')
      ? <DeviceOrientation>[DeviceOrientation.portraitUp]
      : <DeviceOrientation>[DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight];

  /// The rest of the app is portrait.
  static const List<DeviceOrientation> menuOrientations = <DeviceOrientation>[DeviceOrientation.portraitUp];

  /// Set when the bout is a Training lesson: a goal strip is drawn, the lesson
  /// ends the moment its goal is met, and the result screen is skipped.
  final LessonRun? lesson;

  /// The bout ended; the result screen takes over.
  final VoidCallback onFinished;

  /// The player left; nothing was recorded.
  final VoidCallback onLeave;

  @override
  State<FightScreen> createState() => _FightScreenState();
}

/// The three rewarded options on the ring screen before the bell.
enum _Option { wind, glove, star, head }

enum _Chip { idle, working, ready }

enum _Pause { none, corner, tenCount }

enum _LessonEnd { none, met, notYet }

class _FightScreenState extends State<FightScreen> {
  FightController? _controller;
  BoxingGame? _game;
  StreamSubscription<FightEvent>? _sub;
  _Pause _pause = _Pause.none;
  bool _sheetOpen = false;

  /// Uppercuts thrown in this bout (the uppercut lesson counts them).
  int _uppercuts = 0;
  _LessonEnd _lessonEnd = _LessonEnd.none;

  /// Before the bell: the "Second wind" chip is offered for a few seconds.
  bool _preBell = false;
  List<_Option> _offered = <_Option>[];
  final Map<_Option, _Chip> _chips = <_Option, _Chip>{for (final _Option o in _Option.values) o: _Chip.idle};
  Timer? _bellTimer;
  Timer? _prepTimer;

  /// The first fight's arrows: tap first, then BLOCK at the first wind-up.
  FightHintKind _hint = FightHintKind.none;
  bool _hintsOn = false;
  bool _blockLearned = false;
  final CommentaryEngine _commentary = CommentaryEngine();
  final Stopwatch _clock = Stopwatch()..start();
  final ValueNotifier<String?> _caption = ValueNotifier<String?>(null);
  Timer? _captionTimer;

  /// Calls a moment of the bout: a short caption, and spoken when the phone has a voice
  /// for the app language. Quiet in lessons, with sound off, or with commentary off.
  void _call(CommentaryMoment moment) {
    final AppProviders? app = _app;
    if (app == null || !mounted || widget.lesson != null) {
      return;
    }
    final SettingsModel s = app.settings.settings;
    if (!s.commentaryOn || !s.soundOn) {
      return;
    }
    final CommentaryLine? line = _commentary.offer(moment, _clock.elapsedMilliseconds.toDouble());
    if (line == null) {
      return;
    }
    final String text = commentaryText(AppLocalizations.of(context), line);
    _caption.value = text;
    _captionTimer?.cancel();
    _captionTimer = Timer(const Duration(milliseconds: 2600), () => _caption.value = null);
    final SpeechPort? speech = app.speech;
    if (speech != null) {
      unawaited(speech.speak(text, speechTag(Localizations.localeOf(context))));
    }
  }


  /// The end of the fight: a banner, and over a knockout the referee's count.
  String? _endBanner;
  int _endCount = 0;
  Timer? _endTimer;
  Timer? _downTimer;

  void _endSequence() {
    final FightView? v = _app?.fight.value;
    if (v == null || v.config.mode == FightMode.endurance) {
      widget.onFinished();
      return;
    }
    final AppLocalizations l = AppLocalizations.of(context);
    _hintsOn = false;
    final FightEnd? end = v.state.end;
    if (end == FightEnd.struggleDefeated) {
      setState(() {
        _endBanner = l.fightEndKnockout;
        _endCount = 0;
      });
      _endTimer = Timer.periodic(const Duration(milliseconds: GameTuning.endCountMs), (Timer t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        if (_endCount >= 10) {
          t.cancel();
          widget.onFinished();
          return;
        }
        setState(() => _endCount++);
        unawaited(_app?.audio?.play(GameTuning.soundCount) ?? Future<void>.value());
      });
      return;
    }
    setState(() => _endBanner = end == FightEnd.playerDown ? l.fightEndDown : l.fightEndDecision);
    _endTimer = Timer(const Duration(milliseconds: GameTuning.endBannerMs), widget.onFinished);
  }

  void _setHint(FightHintKind k) {
    if (_hintsOn && _hint != k && mounted) {
      setState(() => _hint = k);
    }
  }

  /// The boosts this bout offers: Head start for an Endurance run, the other
  /// three for Journey, Trials and Sparring.
  List<_Option> get _options => _app?.fight.value?.config.mode == FightMode.endurance ? const <_Option>[_Option.head] : const <_Option>[_Option.wind, _Option.glove, _Option.star];

  int _stored(_Option o) => _app?.progress.progress.boostCount(o.name) ?? 0;

  String _chipLabel(AppLocalizations l, _Option o) {
    final bool ready = _chips[o] == _Chip.ready;
    final int n = _stored(o);
    final String tail = n > 0 ? '×$n' : rewardPlayGlyph;
    switch (o) {
      case _Option.wind:
        return ready ? l.fightSecondWindReady : '${l.fightSecondWind} · $tail';
      case _Option.glove:
        return ready ? l.fightGloveTrialReady : '${l.fightGloveTrial} · $tail';
      case _Option.star:
        return ready ? l.fightStarChanceReady : '${l.fightStarChance} · $tail';
      case _Option.head:
        return ready ? l.fightHeadStartReady : '${l.fightHeadStart} · $tail';
    }
  }

  void _ring() {
    _bellTimer?.cancel();
    _prepTimer?.cancel();
    if (!mounted || _controller == null) {
      return;
    }
    if (_preBell) {
      setState(() => _preBell = false);
    }
    _controller!.begin();
    _call(CommentaryMoment.roundStart);
  }

  void _applyOption(_Option option) {
    switch (option) {
      case _Option.wind:
        _controller?.secondWind = true;
      case _Option.glove:
        _app!.fight.arm(gloveTrial: true);
        _game?.fightWorld.fighter.look = LookMapper.boxer(ProfileRules.wornLook(_app!.progress.progress), gloveTrial: true);
      case _Option.star:
        _app!.fight.arm(starChance: true);
      case _Option.head:
        _app!.fight.headStart();
    }
  }

  Future<void> _watch(_Option option) async {
    if (_chips[option] != _Chip.idle || _chips.containsValue(_Chip.working)) {
      return;
    }
    // A boost the player already holds is used straight away; otherwise an ad earns it.
    if (_stored(option) > 0) {
      unawaited(_app!.progress.useBoost(option.name));
      _applyOption(option);
      setState(() => _chips[option] = _Chip.ready);
      return;
    }
    setState(() => _chips[option] = _Chip.working);
    RewardResult result = RewardResult.notEarned;
    try {
      result = await _app!.rewards.watch();
    } on Object {
      result = RewardResult.notEarned;
    }
    if (!mounted) {
      return;
    }
    final bool earned = result == RewardResult.earned;
    if (earned) {
      _applyOption(option);
    }
    setState(() => _chips[option] = earned ? _Chip.ready : _Chip.idle);
  }

  // ---- Endurance Revive ----------------------------------------------------

  bool _reviveOffer = false;
  bool _reviveUsed = false;
  bool _reviveWorking = false;

  bool _canOfferRevive(AppProviders app) {
    final FightView? v = app.fight.value;
    return v != null &&
        v.config.mode == FightMode.endurance &&
        v.state.end == FightEnd.playerDown &&
        !_reviveUsed &&
        (app.progress.progress.boostCount('revive') > 0 || app.rewards.available);
  }

  String _reviveLabel(AppLocalizations l, AppProviders app) {
    final int n = app.progress.progress.boostCount('revive');
    final String tail = n > 0 ? '×$n' : rewardPlayGlyph;
    return '${l.fightRevive} · $tail';
  }

  Future<void> _doRevive() async {
    final AppProviders? app = _app;
    if (app == null || _reviveWorking) {
      return;
    }
    setState(() => _reviveWorking = true);
    bool ok = app.progress.progress.boostCount('revive') > 0;
    if (ok) {
      unawaited(app.progress.useBoost('revive'));
    } else {
      RewardResult result = RewardResult.notEarned;
      try {
        result = await app.rewards.watch();
      } on Object {
        result = RewardResult.notEarned;
      }
      ok = result == RewardResult.earned;
    }
    if (!mounted) {
      return;
    }
    setState(() => _reviveWorking = false);
    if (ok && (_controller?.revive() ?? false)) {
      setState(() {
        _reviveOffer = false;
        _reviveUsed = true;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(widget.setOrientations(FightScreen.fightOrientations));
  }

  AppProviders? _app;

  FightView? get _lessonView => _app?.fight.value;

  FightController _ensure(AppProviders app) {
    _app = app;
    final FightController? existing = _controller;
    if (existing != null) {
      return existing;
    }
    final FightController c = FightController(
      fight: app.fight,
      input: app.fight.value?.config.easy ?? false ? OneTapStrategy() : TapSwipeStrategy(),
      autoCounter: app.fight.value?.config.easy ?? false,
      restMs: (app.fight.value?.config.easy ?? false) ? GameTuning.easyRestMs : GameTuning.interExchangeMs,
      nowMs: FightController.stopwatchClock(),
      haptics: app.haptics,
      audio: app.audio,
    );
    _sub = c.events.listen(_onEvent);
    _controller = c;
    if (widget.lesson != null) {
      app.fight.addListener(_checkLesson);
    } else {
      app.fight.addListener(_watchBout);
    }
    final FightView? first = app.fight.value;
    // Boosts the player already holds can be switched on before the bell; the bell waits for the
    // Start button. Ads are offered on the opponent card, not here. Never in a lesson or in Daily
    // (the same seeded bout for everyone).
    final bool offerStored = widget.lesson == null && first != null && first.config.mode != FightMode.daily;
    _offered = offerStored ? _options.where((_Option o) => _stored(o) > 0).toList() : <_Option>[];
    final bool offerWind = _offered.isNotEmpty;
    _preBell = offerWind;
    WidgetsBinding.instance.addPostFrameCallback((_) => app.immersive.value = true);
    _hintsOn = widget.lesson == null && (first?.config.easy ?? false) && app.progress.value.progress.bouts.isEmpty;
    if (_hintsOn) {
      _hint = FightHintKind.tap;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (!offerWind) {
        c.begin();
      }
    });
    return c;
  }

  /// Ends the lesson the moment its goal is met.
  int _weightLevel = 0;
  int _commentRound = 0;
  double _roundStartWeight = 0;
  int _tenSecondsRound = 0;

  /// Calls the bout's milestones: the opponent's Weight passing three quarters, half and a quarter,
  /// and the last ten seconds of a round (counted as the round clock on screen counts them).
  void _watchBout() {
    final FightView? v = _app?.fight.value;
    if (v == null || widget.lesson != null || v.state.end != null) {
      return;
    }
    if (v.state.round != _commentRound) {
      // Each round has its own milestones: the Weight he loses in this round (round one counts from the full Weight).
      _commentRound = v.state.round;
      _roundStartWeight = v.state.round <= 1 ? v.state.startingWeight : v.state.weight;
      _weightLevel = 0;
    }
    final double left = _roundStartWeight <= 0 ? 1 : v.state.weight / _roundStartWeight;
    final int level = left <= 0.25 ? 3 : (left <= 0.5 ? 2 : (left <= 0.75 ? 1 : 0));
    if (level > _weightLevel) {
      _weightLevel = level;
      _call(const <CommentaryMoment>[CommentaryMoment.weightThree, CommentaryMoment.weightHalf, CommentaryMoment.weightQuarter][level - 1]);
    }
    final int done = v.history.where((ExchangeRecord r) => r.round == v.state.round).length;
    final int total = v.state.exchangesPerRound;
    final double secondsLeft = GameTuning.roundSecondsFor(v.state.round) * (total - done.clamp(0, total)) / total;
    if (secondsLeft <= 10 && secondsLeft > 0 && _tenSecondsRound != v.state.round) {
      _tenSecondsRound = v.state.round;
      _call(CommentaryMoment.lastSeconds);
    }
  }

  void _checkLesson() {
    final LessonRun? run = widget.lesson;
    final FightView? v = _lessonView;
    if (run == null || v == null || _lessonEnd != _LessonEnd.none) {
      return;
    }
    final bool breathUsed = v.state.player.breathCharges < PlayerState.breathPerRound;
    if (TrainingLessons.isMet(run.lesson, v.history, breathUsed: breathUsed, uppercuts: _uppercuts)) {
      _controller?.pause();
      setState(() => _lessonEnd = _LessonEnd.met);
      final AppProviders app = _app!;
      final String id = run.lesson.id;
      if (!app.settings.settings.trainingDone.contains(id)) {
        unawaited(app.settings.update((SettingsModel m) => m.copyWith(trainingDone: <String>[...m.trainingDone, id])));
      }
    }
  }

  void _onEvent(FightEvent e) {
    switch (e) {
      case FightPaused(:final PauseReason reason):
        switch (reason) {
          case PauseReason.corner:
            _call(CommentaryMoment.roundEnd);
            setState(() => _pause = _Pause.corner);
          case PauseReason.tenCount:
            _call(CommentaryMoment.playerDown);
            // He falls in view first; the count panel opens once he is down.
            _downTimer?.cancel();
            _downTimer = Timer(const Duration(milliseconds: GameTuning.downViewMs), () {
              if (mounted) {
                setState(() => _pause = _Pause.tenCount);
              }
            });
          case PauseReason.finished:
            final FightEnd? end = _app?.fight.value?.state.end;
            _call(
              end == FightEnd.decisionWon
                  ? CommentaryMoment.win
                  : (end == FightEnd.struggleDefeated ? CommentaryMoment.foeDown : CommentaryMoment.loss),
            );
            if (widget.lesson == null && _app != null && _canOfferRevive(_app!)) {
              setState(() => _reviveOffer = true);
            } else if (widget.lesson == null) {
              if (_app?.fight.value?.config.easy ?? false) {
                _endSequence();
              } else {
                widget.onFinished();
              }
            } else if (_lessonEnd == _LessonEnd.none) {
              setState(() => _lessonEnd = _LessonEnd.notYet);
            }
          case PauseReason.user:
            {}
        }
      case FightResumed():
        if (_pause == _Pause.corner) {
          _call(CommentaryMoment.roundStart);
        }
        if (_pause != _Pause.none) {
          setState(() => _pause = _Pause.none);
        }
      case TelegraphStarted(:final MoveDef move):
        if (move.kind == MoveKind.heavy) {
          _call(CommentaryMoment.windUp);
        }
        if (!_blockLearned) {
          _setHint(FightHintKind.block);
        }
      case ResponseRegistered(:final Quality quality):
        if (quality == Quality.perfect) {
          _call(CommentaryMoment.perfectBlock);
        } else if (quality == Quality.good) {
          _call(CommentaryMoment.blocked);
        }
        _blockLearned = true;
        _setHint(FightHintKind.none);
      case PlayerPunched():
        if (_hint == FightHintKind.tap) {
          _setHint(FightHintKind.none);
        }
      case ExchangeResolved(:final ExchangeRecord record):
        if (_hint == FightHintKind.block) {
          _setHint(FightHintKind.none);
        }
        if (record.counter == OpeningAction.combo && record.outcome.damageDealt > 0) {
          _call(CommentaryMoment.combo);
        } else if (record.outcome.damageTaken > 0 && (_app?.fight.value?.state.player.resolve ?? PlayerState.maxResolve) < PlayerState.maxResolve ~/ 3) {
          _call(CommentaryMoment.hurt);
        }
      case PlayerUppercut():
        _call(CommentaryMoment.uppercutLanded);
        setState(() => _uppercuts = _controller?.uppercutsThrown ?? _uppercuts + 1);
        _checkLesson();
      case PowerPunched():
        _call(CommentaryMoment.superPunch);
      case SecondWindUsed():
        _call(CommentaryMoment.getUp);
      case OpeningOpened():
      case GuardRaised():
      case GuardDropped():
        {}
    }
  }

  Future<void> _showPause(AppLocalizations l, FightController c) async {
    if (_sheetOpen) {
      return;
    }
    _sheetOpen = true;
    c.pause();
    _app?.fightPaused.value = true;
    unawaited(_app?.speech?.stop() ?? Future<void>.value());
    final bool leave = await showAppBottomSheet<bool>(
          context,
          barrierLabel: l.fightResume,
          builder: (BuildContext sheet) => _PauseSheet(l: l),
        ) ??
        false;
    _sheetOpen = false;
    if (!mounted) {
      return;
    }
    if (!leave) {
      _app?.fightPaused.value = false;
      c.resume();
      return;
    }
    final bool sure = await showAppDialog<bool>(
          context,
          barrierLabel: l.fightStay,
          dialog: AppDialog(
            title: l.fightLeaveTitle,
            message: l.fightLeaveBody,
            primary: AppDialogAction(label: l.fightStay, onPressed: () => Navigator.of(context).pop(false)),
            secondary: AppDialogAction(label: l.fightLeave, onPressed: () => Navigator.of(context).pop(true)),
          ),
        ) ??
        false;
    if (!mounted) {
      return;
    }
    if (sure) {
      // Portrait first, so the menu never shows in landscape while the fight screen closes.
      unawaited(widget.setOrientations(FightScreen.menuOrientations));
      AppScope.of(context).fight.abandon();
      widget.onLeave();
    } else {
      _app?.fightPaused.value = false;
      c.resume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppProviders app = AppScope.of(context);
    final AppTheme theme = AppTheme.of(context);
    final FightView? view = app.fight.value;
    if (view == null) {
      return const SizedBox.shrink();
    }
    final FightController c = _ensure(app);
    final BoxingGame game = _game ??= BoxingGame(
      controller: c,
      palette: theme.palette,
      struggleId: view.struggle.id,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      render3d: kRender3d,
      look: LookMapper.boxer(ProfileRules.wornLook(app.progress.progress), gloveTrial: view.config.gloveTrial),
    );
    final FightHudLabels labels = FightHudLabels(
      resolve: l.hudResolve,
      stamina: l.hudStamina,
      weight: l.hudWeight,
      breath: l.hudBreath,
      pause: l.hudPause,
      roundLabel: view.config.mode == FightMode.endurance ? l.enduranceRound : (int round) => l.roundLabel(round, 3),
      moveName: l.moveName,
      block: l.fightBlock,
      superPunch: l.fightSuper,
      uppercut: l.fightUppercut,
      scoreYou: l.fightScoreYou,
      scoreFoe: l.fightScoreFoe,
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop && !_sheetOpen) {
          unawaited(_showPause(l, c));
        }
      },
      child: ColoredBox(
      color: theme.palette.bgPrimary,
      child: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            FightArena(game: game, controller: c, labels: labels, locale: app.locale.value, onPause: () => unawaited(_showPause(l, c)), simple: view.config.easy),
            if (widget.lesson != null)
              ListenableBuilder(
                listenable: app.fight,
                builder: (BuildContext context, Widget? _) {
                  final FightView now = app.fight.value ?? view;
                  final bool breathUsed = now.state.player.breathCharges < PlayerState.breathPerRound;
                  return LessonCoach(lesson: widget.lesson!.lesson, done: TrainingLessons.progress(widget.lesson!.lesson, now.history, breathUsed: breathUsed, uppercuts: _uppercuts));
                },
              ),
            if (widget.lesson == null && app.progress.value.progress.bouts.isEmpty)
              Positioned(
                top: Sp.xxl,
                left: Sp.lg,
                right: Sp.lg,
                child: IgnorePointer(
                  child: ListenableBuilder(
                    listenable: app.fight,
                    builder: (BuildContext context, Widget? _) {
                      final FightView now = app.fight.value ?? view;
                      if (now.history.length >= 4 || _pause != _Pause.none) {
                        return const SizedBox.shrink();
                      }
                      return Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: theme.palette.bgSecondary, borderRadius: BorderRadius.circular(Radii.chip), border: Border.all(color: theme.palette.hairline, width: Strokes.hairline)),
                          child: Padding(padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm), child: Text(l.fightCue, style: theme.text.callout)),
                        ),
                      );
                    },
                  ),
                ),
              ),
            FightHint(kind: (_preBell || _pause != _Pause.none) ? FightHintKind.none : _hint, tapLabel: l.fightHintTap, blockLabel: l.fightHintBlock),
            if (_preBell)
              Positioned.fill(
                // Above the ring, so the offers never cover the two fighters.
                child: Align(
                  alignment: const Alignment(0, -0.12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Wrap(
                        spacing: Sp.md,
                        runSpacing: Sp.sm,
                        alignment: WrapAlignment.center,
                        children: <Widget>[
                          for (final _Option o in _offered)
                            Builder(builder: (BuildContext context) {
                              final bool usable = _chips[o] == _Chip.idle && _stored(o) > 0;
                              return Semantics(
                                button: true,
                                enabled: usable,
                                label: _chipLabel(l, o),
                                excludeSemantics: true,
                                onTap: usable ? () => _watch(o) : null,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: usable ? () => _watch(o) : null,
                                  child: Opacity(
                                    opacity: usable || _chips[o] == _Chip.ready ? 1 : 0.5,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(color: theme.palette.bgSecondary, borderRadius: BorderRadius.circular(Radii.chip), border: Border.all(color: _chips[o] == _Chip.ready ? theme.palette.success : theme.palette.accent, width: Strokes.hairline)),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.md),
                                        child: Text(_chipLabel(l, o), style: theme.text.callout),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                      const SizedBox(height: Sp.md),
                      PrimaryButton(label: l.opponentStart, icon: AppIcons.fight, expand: false, onPressed: _chips.containsValue(_Chip.working) ? null : _ring),
                    ],
                  ),
                ),
              ),
            Positioned.fill(child: CommentaryCaption(text: _caption)),
            if (_reviveOffer)
              Positioned.fill(
                child: ColoredBox(
                  color: const Color(0xCC000000),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(l.reviveTitle, style: theme.text.title1),
                        const SizedBox(height: Sp.lg),
                        PrimaryButton(
                          label: _reviveLabel(l, app),
                          icon: AppIcons.star,
                          expand: false,
                          onPressed: _reviveWorking ? null : () => unawaited(_doRevive()),
                        ),
                        const SizedBox(height: Sp.md),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _reviveWorking
                              ? null
                              : () {
                                  setState(() => _reviveOffer = false);
                                  widget.onFinished();
                                },
                          child: Padding(
                            padding: const EdgeInsets.all(Sp.md),
                            child: Text(l.reviveNo, style: theme.text.callout),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_endBanner != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(_endBanner!, style: theme.text.display.copyWith(color: const Color(0xFFFFFFFF), fontWeight: FontWeight.w900, shadows: const <Shadow>[Shadow(color: Color(0xFF000000), blurRadius: 10)])),
                        if (_endCount > 0)
                          Text('$_endCount', style: theme.text.display.copyWith(color: const Color(0xFFFFC107), fontSize: 72, fontWeight: FontWeight.w900, shadows: const <Shadow>[Shadow(color: Color(0xFF000000), blurRadius: 10)])),
                      ],
                    ),
                  ),
                ),
              ),
            if (_pause == _Pause.corner)
              ListenableBuilder(
                listenable: app.fight,
                builder: (BuildContext context, Widget? _) {
                  final FightView now = app.fight.value ?? view;
                  return CornerScreen(
                    round: now.state.round,
                    stance: now.stance,
                    simple: view.config.easy,
                    scoreCard: view.config.easy
                        ? ScoreCard(
                            rows: <RoundCard>[...app.fight.roundCards, if (app.fight.currentCard != null) app.fight.currentCard!],
                            youLabel: l.fightScoreYou,
                            foeLabel: l.fightScoreFoe,
                            locale: app.locale.value,
                          )
                        : null,
                    onStance: app.fight.changeStance,
                    onNextRound: () {
                      app.fight.endCorner();
                      c.resume();
                    },
                  );
                },
              ),
            if (_pause == _Pause.tenCount)
              TenCountScreen(
                simple: view.config.easy,
                onRise: (int goodTaps) {
                  app.fight.rise(goodTaps);
                  c.resume();
                },
              ),
            if (widget.lesson != null && _lessonEnd != _LessonEnd.none)
              Positioned.fill(child: LessonOverlay(run: widget.lesson!, met: _lessonEnd == _LessonEnd.met)),
          ],
        ),
      ),
      ),
    );
  }

  @override
  void dispose() {
    _bellTimer?.cancel();
    _prepTimer?.cancel();
    _endTimer?.cancel();
    _downTimer?.cancel();
    _captionTimer?.cancel();
    _caption.dispose();
    unawaited(_app?.speech?.stop() ?? Future<void>.value());
    _app?.fightPaused.value = false;
    final AppProviders? appRef = _app;
    if (appRef != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => appRef.immersive.value = false);
    }
    _app?.fight.removeListener(_checkLesson);
    _app?.fight.removeListener(_watchBout);
    unawaited(_sub?.cancel());
    unawaited(_controller?.dispose());
    unawaited(widget.setOrientations(FightScreen.menuOrientations));
    super.dispose();
  }
}

class _PauseSheet extends StatelessWidget {
  const _PauseSheet({required this.l});

  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    return AppBottomSheet(
      title: l.fightPauseTitle,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppRow(label: l.fightResume, onPressed: () => Navigator.of(context).pop(false)),
          const SizedBox(height: Sp.xs),
          AppRow(label: l.fightLeave, onPressed: () => Navigator.of(context).pop(true)),
        ],
      ),
    );
  }
}
