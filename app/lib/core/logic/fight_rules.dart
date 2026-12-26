import '../models/exchange_record.dart';
import '../models/fight_state.dart';
import '../models/player_state.dart';
import '../models/struggle_def.dart';

/// Tuning for rounds, downs and the decision. These are tuning values.
abstract final class FightTuning {
  static const int exchangesPerRound = FightState.defaultExchangesPerRound;

  /// Exchanges in a round of the tap game, by tier (1 to 4): a stronger
  /// opponent attacks more often, and the round still lasts about 45 seconds
  /// (see GameTuning.tapCycleMs).
  static const List<int> tapExchangesPerRound = <int>[22, 26, 31, 37];

  static int tapExchanges(int tier) => tapExchangesPerRound[(tier < 1 ? 1 : (tier > 4 ? 4 : tier)) - 1];
  static const int downsToEnd = 3;

  /// Extra starting Stamina (and cap) from the Endurance rewarded ad. A
  /// starting number for tuning.
  static const int rewardStamina = 20;

  /// The one-tap game's struggles have this many times their Weight, so a bout
  /// lasts a minute or more rather than a few exchanges.
  static const int easyWeightFactor = 60;

  /// The percent of a move's damage that reaches the player in the tap game,
  /// by tier 1 to 4: a stronger opponent hits harder (and attacks more often,
  /// see tapExchangesPerRound). Raised by 40% when the bout went from three 60-second rounds to
  /// 45, 40 and 35 seconds: with a third fewer exchanges the player was losing a third less Resolve
  /// over a bout, which made the foe too easy to beat (rounds two and three add [roundHitPercent]). Replaces the per-struggle numbers, which were
  /// tuned for a player timing every block by hand. Set by the balance test.
  static const List<int> tapIncomingPercent = <int>[16, 18, 14, 9];

  /// Percent of that damage in rounds 1, 2 and 3: the opponent hits harder as the bout goes on.
  static const List<int> roundHitPercent = <int>[100, 110, 120];

  /// In the tap game a good (not perfect) block lets this much of the damage through, by round:
  /// only a block pressed right on the beat is worth a lot.
  static const List<int> tapGoodGuardPercent = <int>[55, 60, 65];

  static int tapGoodGuard(int round) => tapGoodGuardPercent[(round < 1 ? 1 : (round > tapGoodGuardPercent.length ? tapGoodGuardPercent.length : round)) - 1];

  /// The last struggle's moves are mostly fakes, baits and drains, so its average hit is half the
  /// other last-tier foes'. In the tap game its damage is doubled to make up for it.
  static const int finalIncomingPercent = 200;

  static int roundHit(int round) => roundHitPercent[(round < 1 ? 1 : (round > roundHitPercent.length ? roundHitPercent.length : round)) - 1];

  static int tapIncoming(int tier) => tapIncomingPercent[(tier < 1 ? 1 : (tier > 4 ? 4 : tier)) - 1];

  /// A counter after a block removes this many times its usual damage in the
  /// tap game (the Weight is much bigger there).
  static const int tapCounterScale = 2;

  /// Starting Stamina in the one-tap game, so it never runs out.
  static const int endlessStamina = 100000;

  /// Percent of the struggle's starting Weight it gets back when it rises once.
  static const int riseRestorePercent = 30;

  /// Resolve restored after a ten-count: base plus per good tap, capped.
  static const int riseBaseResolve = 20;
  static const int risePerTap = 6;
  static const int riseMaxResolve = 60;

  /// Stamina restored by the corner between rounds.
  static const int cornerStaminaRefill = 60;
  static const int cornerResolveRefill = 15;

  /// Points charged against the player for each down in a decision.
  static const int pointsPerDown = 15;

  /// Endurance: the struggle never runs out of Weight (its Weight is
  /// multiplied by this), and each [endurancePaceEvery] exchanges every tell
  /// is [endurancePaceStepMs] shorter, up to [endurancePaceMaxCutMs].
  static const int enduranceWeightFactor = 1000;
  static const int endurancePaceEvery = 6;
  static const int endurancePaceStepMs = 15;
  static const int endurancePaceMaxCutMs = 200;
}

/// The pure rules that move a bout from one snapshot to the next.
abstract final class FightRules {
  /// Applies one resolved exchange. Callers pass the record the resolver made.
  /// With [endless] (Endurance) the bout has no last round and no decision: it
  /// ends only when the player is down for the last time.
  static FightState apply(FightState state, ExchangeRecord record, StruggleDef struggle, {bool endless = false}) {
    if (state.isFinished) {
      return state;
    }
    int weight = state.weight - record.outcome.damageDealt;
    PlayerState player = state.player.copyWith(
      resolve: state.player.resolve - record.outcome.damageTaken,
      stamina: (state.player.stamina + record.outcome.staminaChange).clamp(0, state.player.staminaCap),
    );
    int rises = state.struggleRises;
    final int nextIndex = state.exchangeIndex + 1;

    if (weight <= 0) {
      if (struggle.hasTrait(StruggleTrait.resilient) && rises == 0) {
        rises = 1;
        weight = (state.startingWeight * FightTuning.riseRestorePercent) ~/ 100;
      } else {
        return state.copyWith(
          weight: 0,
          player: player,
          exchangeIndex: nextIndex,
          phase: FightPhase.finished,
          end: FightEnd.struggleDefeated,
          struggleRises: rises,
        );
      }
    }

    if (player.isDown) {
      player = player.copyWith(resolve: 0, downs: player.downs + 1);
      if (player.downs >= FightTuning.downsToEnd) {
        return state.copyWith(
          weight: weight,
          player: player,
          exchangeIndex: nextIndex,
          phase: FightPhase.finished,
          end: FightEnd.playerDown,
          struggleRises: rises,
        );
      }
      return state.copyWith(
        weight: weight,
        player: player,
        exchangeIndex: nextIndex,
        phase: FightPhase.tenCount,
        struggleRises: rises,
      );
    }

    final bool roundOver = nextIndex >= state.round * state.exchangesPerRound;
    if (roundOver) {
      if (!endless && state.round >= FightState.roundsPerBout) {
        return state.copyWith(
          weight: weight,
          player: player,
          exchangeIndex: nextIndex,
          phase: FightPhase.finished,
          end: decision(state.startingWeight, weight, player),
          struggleRises: rises,
        );
      }
      return state.copyWith(
        weight: weight,
        player: player,
        exchangeIndex: nextIndex,
        phase: FightPhase.corner,
        struggleRises: rises,
      );
    }

    return state.copyWith(
      weight: weight,
      player: player,
      exchangeIndex: nextIndex,
      phase: FightPhase.telegraph,
      struggleRises: rises,
    );
  }

  /// Resolves the ten-count after [goodTaps] timed taps. Resolve comes back
  /// partly; the bout carries on from the next exchange (or the corner).
  static FightState rise(FightState state, int goodTaps, {bool endless = false}) {
    if (state.phase != FightPhase.tenCount) {
      return state;
    }
    final int taps = goodTaps < 0 ? 0 : goodTaps;
    int resolve = FightTuning.riseBaseResolve + taps * FightTuning.risePerTap;
    if (resolve > FightTuning.riseMaxResolve) {
      resolve = FightTuning.riseMaxResolve;
    }
    final PlayerState player = state.player.copyWith(resolve: resolve);
    final bool roundOver = state.exchangeIndex >= state.round * state.exchangesPerRound;
    if (roundOver) {
      if (!endless && state.round >= FightState.roundsPerBout) {
        return state.copyWith(
          player: player,
          phase: FightPhase.finished,
          end: decision(state.startingWeight, state.weight, player),
        );
      }
      return state.copyWith(player: player, phase: FightPhase.corner);
    }
    return state.copyWith(player: player, phase: FightPhase.telegraph);
  }

  /// Uses one Breath: restores stamina in full. Does nothing with none left.
  static FightState breathe(FightState state) {
    if (state.isFinished || state.player.breathCharges <= 0) {
      return state;
    }
    return state.copyWith(
      player: state.player.copyWith(
        stamina: state.player.staminaCap,
        breathCharges: state.player.breathCharges - 1,
      ),
    );
  }

  /// Ends the corner: refills stamina (halved against Crowding), a little
  /// Resolve, a fresh Breath, and starts the next round.
  static FightState endCorner(FightState state, StruggleDef struggle) {
    if (state.phase != FightPhase.corner) {
      return state;
    }
    final bool crowded = struggle.hasTrait(StruggleTrait.crowding);
    final int refill = crowded ? FightTuning.cornerStaminaRefill ~/ 2 : FightTuning.cornerStaminaRefill;
    final PlayerState p = state.player;
    return state.copyWith(
      round: state.round + 1,
      phase: FightPhase.telegraph,
      player: p.copyWith(
        stamina: (p.stamina + refill).clamp(0, p.staminaCap),
        resolve: (p.resolve + FightTuning.cornerResolveRefill).clamp(0, PlayerState.maxResolve),
        breathCharges: PlayerState.breathPerRound,
      ),
    );
  }

  /// A free punch from the player's taps. It wears the Weight down; the last
  /// of it ends the bout (a resilient struggle gets up once, as after a counter).
  static FightState punchLanded(FightState state, int damage, StruggleDef struggle) {
    if (state.isFinished || damage <= 0) {
      return state;
    }
    final int weight = state.weight - damage;
    if (weight > 0) {
      return state.copyWith(weight: weight);
    }
    if (struggle.hasTrait(StruggleTrait.resilient) && state.struggleRises == 0) {
      return state.copyWith(weight: (state.startingWeight * FightTuning.riseRestorePercent) ~/ 100, struggleRises: 1);
    }
    return state.copyWith(weight: 0, phase: FightPhase.finished, end: FightEnd.struggleDefeated);
  }

  /// The player's points in a decision (and on the live scoreboard): the
  /// percent of the struggle's Weight removed so far.
  static int playerPoints(int startingWeight, int weight) =>
      startingWeight <= 0 ? 0 : (((startingWeight - weight) * 100) ~/ startingWeight).clamp(0, 100);

  /// The struggle's points: the Resolve the player has lost, and the downs.
  static int struggleStrength(PlayerState player) =>
      (PlayerState.maxResolve - player.resolve) + player.downs * FightTuning.pointsPerDown;

  /// Points decision after round three. A tie goes to the player.
  static FightEnd decision(int startingWeight, int weight, PlayerState player) {
    return playerPoints(startingWeight, weight) >= struggleStrength(player) ? FightEnd.decisionWon : FightEnd.decisionLost;
  }
}
