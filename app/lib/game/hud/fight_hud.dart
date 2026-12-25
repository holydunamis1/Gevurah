import 'package:flutter/widgets.dart';

import '../../core/models/fight_state.dart';
import '../../core/models/move_def.dart';
import '../../core/models/player_state.dart';
import '../../providers/fight_provider.dart';
import '../../theme/app_icon.dart';
import '../../theme/app_theme.dart';
import '../../theme/icon_aliases.dart';
import '../../theme/tokens.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_chip.dart';
import '../../widgets/fight_meter.dart';
import '../../widgets/icon_chip.dart';
import '../../widgets/pressable.dart';
import '../../widgets/tell_overlay.dart';
import '../../core/logic/fight_rules.dart';
import '../fight_controller.dart';
import '../tuning.dart';

/// Every word the HUD shows, in the player's language. Supplied by the screen.
class FightHudLabels {
  const FightHudLabels({
    required this.resolve,
    required this.stamina,
    required this.weight,
    required this.breath,
    required this.pause,
    required this.roundLabel,
    required this.moveName,
    this.block = 'BLOCK',
    this.superPunch = 'SUPER',
    this.uppercut = 'UPPERCUT',
    this.scoreYou = 'You',
    this.scoreFoe = 'Foe',
  });

  final String resolve;
  final String stamina;
  final String weight;
  final String breath;
  final String pause;

  /// For example "Round 2 of 3".
  final String Function(int round) roundLabel;
  final String Function(MoveKind kind) moveName;

  /// The tap game's two buttons and the two sides of the live score.
  final String block;
  final String superPunch;
  final String uppercut;
  final String scoreYou;
  final String scoreFoe;
}

/// The overlay HUD: three meters, the round, a Breath button, a pause button and
/// the tell. Plain Flutter widgets, so every script and direction renders right.
/// It never shows a verse: scripture appears only in pauses.
class FightHud extends StatelessWidget {
  const FightHud({super.key, required this.controller, required this.labels, required this.locale, required this.onPause, this.simple = false});

  final FightController controller;
  final FightHudLabels labels;

  /// The language code, for number formatting.
  final String locale;
  final VoidCallback onPause;

  /// The tap game: only Resolve and Weight, a live score, BLOCK, SUPER and the power meter.
  final bool simple;

  @override
  Widget build(BuildContext context) {
    final AppTheme theme = AppTheme.of(context);
    return ListenableBuilder(
      listenable: controller.fight,
      builder: (BuildContext context, Widget? _) {
        final FightView? v = controller.fight.value;
        if (v == null) {
          return const SizedBox.shrink();
        }
        final FightState s = v.state;
        final PlayerState p = s.player;
        final Widget weight = FightMeter(kind: MeterKind.weight, value: s.weight, max: s.startingWeight <= 0 ? 1 : s.startingWeight, label: labels.weight, valueText: formatNumber(s.weight, locale));
        final Widget resolve = FightMeter(kind: MeterKind.resolve, value: p.resolve, max: PlayerState.maxResolve, label: labels.resolve, valueText: formatNumber(p.resolve, locale));
        final Widget stamina = FightMeter(kind: MeterKind.stamina, value: p.stamina, max: p.staminaCap, label: labels.stamina, valueText: formatNumber(p.stamina, locale));
        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            final bool wide = box.maxWidth > box.maxHeight;
            return Padding(
              padding: const EdgeInsets.all(Sp.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(child: weight),
                        const SizedBox(width: Sp.md),
                        Expanded(child: resolve),
                        if (!simple) ...<Widget>[
                          const SizedBox(width: Sp.md),
                          Expanded(child: stamina),
                        ],
                      ],
                    )
                  else ...<Widget>[
                    weight,
                    const SizedBox(height: Sp.sm),
                    resolve,
                    if (!simple) ...<Widget>[
                      const SizedBox(height: Sp.sm),
                      stamina,
                    ],
                  ],
                  const SizedBox(height: Sp.sm),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: simple
                          ? Wrap(
                              spacing: Sp.sm,
                              runSpacing: Sp.xs,
                              children: <Widget>[
                                AppChip(label: '${labels.roundLabel(s.round)}  ${_clock(v)}'),
                                _ScoreChip(
                                  you: FightRules.playerPoints(s.startingWeight, s.weight),
                                  foe: FightRules.struggleStrength(p),
                                  youLabel: labels.scoreYou,
                                  foeLabel: labels.scoreFoe,
                                  locale: locale,
                                ),
                              ],
                            )
                          : AppChip(label: labels.roundLabel(s.round)),
                    ),
                  ),
                  const SizedBox(width: Sp.sm),
                  if (!simple) ...<Widget>[
                    _BreathButton(label: labels.breath, charges: p.breathCharges, locale: locale, onPressed: p.breathCharges > 0 ? controller.breathe : null, color: theme.palette.textPrimary),
                    const SizedBox(width: Sp.sm),
                  ],
                  IconChip(icon: AppIcons.pause, semanticLabel: labels.pause, onPressed: onPause),
                ],
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    IgnorePointer(
                      child: Center(
                        child: ValueListenableBuilder<ControllerPhase>(
                          valueListenable: controller.phaseNotifier,
                          builder: (BuildContext context, ControllerPhase phase, Widget? _) {
                            final MoveDef? move = v.move;
                            if (phase != ControllerPhase.waitingResponse || move == null) {
                              return const SizedBox.shrink();
                            }
                            return ValueListenableBuilder<double>(
                              valueListenable: controller.progressNotifier,
                              builder: (BuildContext context, double progress, Widget? _) =>
                                  TellOverlay(kind: move.kind, progress: progress, label: labels.moveName(move.kind)),
                            );
                          },
                        ),
                      ),
                    ),
                    if (simple) _TapControls(controller: controller, labels: labels),
                  ],
                ),
              ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// The round clock for the one-tap game: 45, 40 and 35 seconds, counted down by
/// how many of the round's exchanges are done.
String _clock(FightView v) {
  final int done = v.history.where((r) => r.round == v.state.round).length;
  final int total = v.state.exchangesPerRound;
  final int sec = (GameTuning.roundSecondsFor(v.state.round) * (total - done.clamp(0, total)) / total).round();
  return '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';
}

/// The tap game's controls: a BLOCK button held with one thumb at the bottom
/// left, the power meter at the bottom middle, and at the bottom right an UPPERCUT
/// button (dim until the meter has enough power) with a SUPER button above it that
/// glows only when the meter is full. Taps anywhere else punch; a swipe up is an uppercut.
class _TapControls extends StatelessWidget {
  const _TapControls({required this.controller, required this.labels});

  final FightController controller;
  final FightHudLabels labels;

  @override
  Widget build(BuildContext context) {
    final AppTheme theme = AppTheme.of(context);
    return Stack(
      children: <Widget>[
        Align(
          alignment: Alignment.bottomLeft,
          child: Semantics(
            button: true,
            label: labels.block,
            excludeSemantics: true,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (PointerDownEvent _) => controller.blockDown(),
              onPointerUp: (PointerUpEvent _) => controller.blockUp(),
              onPointerCancel: (PointerCancelEvent _) => controller.blockUp(),
              child: ValueListenableBuilder<bool>(
                valueListenable: controller.blockNotifier,
                builder: (BuildContext context, bool held, Widget? _) => _RoundButton(
                  size: 96,
                  color: held ? const Color(0xFF1565C0) : const Color(0xFF42A5F5),
                  icon: AppIcons.guard,
                  word: labels.block,
                  textColor: const Color(0xFFFFFFFF),
                  style: theme.text.footnote,
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: Sp.md),
            child: ValueListenableBuilder<double>(
              valueListenable: controller.powerNotifier,
              builder: (BuildContext context, double power, Widget? _) => _PowerBar(share: power / GameTuning.powerMax, full: power >= GameTuning.powerMax),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomRight,
          child: ValueListenableBuilder<double>(
            valueListenable: controller.powerNotifier,
            builder: (BuildContext context, double power, Widget? _) {
              final bool ready = power >= GameTuning.uppercutPowerCost;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  if (power >= GameTuning.powerMax)
                    Pressable(
                      semanticLabel: labels.superPunch,
                      onPressed: controller.superPunch,
                      minWidth: 112,
                      minHeight: 112,
                      child: _Pulse(
                        child: _RoundButton(size: 104, color: const Color(0xFFFFC107), icon: AppIcons.tap, word: labels.superPunch, textColor: const Color(0xFF3E2723), style: theme.text.footnote),
                      ),
                    ),
                  Opacity(
                    opacity: ready ? 1 : 0.4,
                    child: Pressable(
                      semanticLabel: labels.uppercut,
                      onPressed: controller.uppercut,
                      minWidth: 96,
                      minHeight: 96,
                      child: _RoundButton(size: 84, color: const Color(0xFFE53935), icon: AppIcons.uppercut, word: labels.uppercut, textColor: const Color(0xFFFFFFFF), style: theme.text.footnote),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.size, required this.color, required this.icon, required this.word, required this.textColor, required this.style});

  final double size;
  final Color color;
  final IconData icon;
  final String word;
  final Color textColor;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, color: color, border: const Border.fromBorderSide(BorderSide(color: Color(0xFFFFFFFF), width: 4))),
      child: SizedBox(
        width: size,
        height: size,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            AppIcon(icon, size: 30, color: textColor),
            Text(word, style: style.copyWith(color: textColor, fontWeight: FontWeight.w900)),
          ],
        ),
      ),
    );
  }
}

/// The power meter: fills as punches land and blocks hold, gold when full.
class _PowerBar extends StatelessWidget {
  const _PowerBar({required this.share, required this.full});

  final double share;
  final bool full;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      height: 12,
      child: DecoratedBox(
        decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFFFFFFF), width: 1.5)),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FractionallySizedBox(
            widthFactor: share.clamp(0.0, 1.0),
            child: DecoratedBox(decoration: BoxDecoration(color: full ? const Color(0xFFFFC107) : const Color(0xFFFF8F00), borderRadius: BorderRadius.circular(6))),
          ),
        ),
      ),
    );
  }
}

/// Grows and shrinks its child to draw the eye. Still with Reduce Motion.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});

  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void initState() {
    super.initState();
    _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (BuildContext context, Widget? child) => Transform.scale(scale: 1 + 0.12 * _c.value, child: child),
      child: widget.child,
    );
  }
}

class _BreathButton extends StatelessWidget {
  const _BreathButton({required this.label, required this.charges, required this.locale, required this.onPressed, required this.color});

  final String label;
  final int charges;
  final String locale;
  final VoidCallback? onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final AppTheme theme = AppTheme.of(context);
    return Pressable(
      onPressed: onPressed,
      semanticLabel: '$label ${formatNumber(charges, locale)}',
      excludeChildSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: theme.palette.bgTertiary, borderRadius: BorderRadius.circular(Radii.chip)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.sm + Sp.xs, vertical: Sp.sm),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppIcon(AppIcons.breath, size: IconSizes.medium, color: color),
              const SizedBox(width: Sp.xs),
              Text(label, style: theme.text.footnote),
              const SizedBox(width: Sp.xs),
              Text(formatNumber(charges, locale), style: theme.text.footnote.copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The live score, "You N - Foe N". When either number goes up a "+N" rises
/// from the chip: green for the player's points, red for the opponent's.
class _ScoreChip extends StatefulWidget {
  const _ScoreChip({required this.you, required this.foe, required this.youLabel, required this.foeLabel, required this.locale});

  final int you;
  final int foe;
  final String youLabel;
  final String foeLabel;
  final String locale;

  @override
  State<_ScoreChip> createState() => _ScoreChipState();
}

class _ScoreChipState extends State<_ScoreChip> with TickerProviderStateMixin {
  late final AnimationController _youPop = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
  late final AnimationController _foePop = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
  int _youGain = 0;
  int _foeGain = 0;

  @override
  void didUpdateWidget(_ScoreChip old) {
    super.didUpdateWidget(old);
    if (widget.you > old.you) {
      _youGain = widget.you - old.you;
      _youPop.forward(from: 0);
    }
    if (widget.foe > old.foe) {
      _foeGain = widget.foe - old.foe;
      _foePop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _youPop.dispose();
    _foePop.dispose();
    super.dispose();
  }

  Widget _pop(AnimationController c, int gain, Color color) {
    return AnimatedBuilder(
      animation: c,
      builder: (BuildContext context, Widget? _) {
        if (!c.isAnimating) {
          return const SizedBox.shrink();
        }
        return Opacity(
          opacity: (1 - c.value).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 26 - 22 * c.value),
            child: Text('+${formatNumber(gain, widget.locale)}', style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w900, shadows: const <Shadow>[Shadow(color: Color(0xFF000000), blurRadius: 4)])),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        AppChip(label: '${widget.youLabel} ${formatNumber(widget.you, widget.locale)} - ${widget.foeLabel} ${formatNumber(widget.foe, widget.locale)}'),
        PositionedDirectional(start: 8, top: 0, child: IgnorePointer(child: _pop(_youPop, _youGain, const Color(0xFF66BB6A)))),
        PositionedDirectional(end: 8, top: 0, child: IgnorePointer(child: _pop(_foePop, _foeGain, const Color(0xFFEF5350)))),
      ],
    );
  }
}
