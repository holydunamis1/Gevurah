import '../core/models/move_def.dart';

/// The single tuning file for the fight scene: controller timing, animation
/// timings, layout and sound ids. Rules and damage live in core; nothing here
/// changes an outcome except the timing windows' surroundings (how long a
/// response or opening stays open), which are set once, here.
abstract final class GameTuning {
  // Controller timing, in milliseconds.

  /// How long after a tap the player's glove actually lands (the punch clip runs from
  /// 0.20 s before its impact frame at 1.8x speed), so the punch sound plays with the
  /// impact and not with the tap. The 2D lunge lands later, so it has its own value.
  static const double punchImpactMs = bool.fromEnvironment('PROTO_3D') ? 110 : 140;

  /// How long after a hit is resolved the opponent's glove lands in view (half the
  /// lunge in 3D, most of it in 2D), so a hit taken sounds when it is seen.
  static const double foeImpactMs = bool.fromEnvironment('PROTO_3D') ? 90 : 145;

  /// How long the response stays open after the beat.
  static const double responseCloseMs = 400;

  /// From the response to the opening's beat.
  static const double openingDelayMs = 350;

  /// How long the opening stays open after its beat.
  static const double openingCloseMs = 400;

  /// How long an exchange's result is shown before the next telegraph.
  static const double resolveShowMs = 450;

  /// A short breath between exchanges.
  static const double interExchangeMs = 250;

  /// A round of the tap game, as the clock shows it: 45, 40 and 35 seconds. Every round has the
  /// same number of exchanges; the opponent attacks faster in the later rounds ([roundPace]), which is
  /// what makes them shorter.
  static const List<int> roundSecondsByRound = <int>[45, 40, 35];

  static int roundSecondsFor(int round) => roundSecondsByRound[(round < 1 ? 1 : (round > roundSecondsByRound.length ? roundSecondsByRound.length : round)) - 1];

  /// The share of a first-round cycle that round [round] takes (1 for round one, then 40/45, 35/45).
  static double roundPace(int round) => roundSecondsFor(round) / roundSecondsByRound.first;

  /// A raised BLOCK absorbs the tell only in the first [heldBlockMaxMs] of a hold; after that the
  /// player must let go and press again.
  static const double heldBlockMaxMs = 2000;

  /// The tap game: one attack cycle (tell, hit, rest) by tier 1 to 4, in
  /// milliseconds. A stronger opponent attacks more often. FightTuning's
  /// tapExchangesPerRound is 45 seconds divided by these.
  static const List<double> tapCycleMs = <double>[2000, 1700, 1450, 1200];
  static const double minRestMs = 150;
  static const double easyRestMs = 600;

  /// Guard-up opponents (every tier): in the rest after every Nth exchange
  /// the opponent holds his guard up for [guardMs]; a tap does only
  /// [guardTapPercent] of its damage then.
  static const int guardFromTier = 1;
  static const List<int> guardEvery = <int>[4, 3, 3, 2];
  static const double guardMs = 650;

  /// Good taps credited when Second wind gets the player back up.
  static const int secondWindTaps = 6;

  /// The bell rings by itself this long after the screen opens, or after the
  /// Second wind ad ends.
  static const int preBellMs = 4000;

  /// The end of a fight: the referee counts to ten over a knockout, one count
  /// every [endCountMs]; the other endings hold their banner for [endBannerMs].
  static const int endCountMs = 260;
  static const int endBannerMs = 1600;
  static const int preBellAfterAdMs = 2500;
  static const int guardTapPercent = 15;

  /// How many taps wear down the opponent of each tier (1 to 4) when none is
  /// blocked or super: the damage of one tap is the starting Weight divided by this.
  /// 4/9 of the old 800/1050/1300/1600 (three rounds of 90 seconds, now 45, 40 and 35),
  /// so a knockout still takes the same taps a second (about 3).
  static const List<int> tapsToKo = <int>[356, 467, 578, 711];

  /// The power meter (0 to 100): each tap, a good block, a perfect block. A
  /// full meter lets the SUPER button throw a punch of [superPercent] of the
  /// starting Weight.
  static const double powerMax = 100;
  static const double powerPerTap = 0.6;
  static const double powerGoodBlock = 2;
  static const double powerPerfectBlock = 6;
  static const int superPercent = 6;

  /// The uppercut (swipe up, or its button): it costs [uppercutPowerCost] of the power meter,
  /// does [uppercutTaps] taps' damage even through a raised guard, and the player cannot
  /// punch for [uppercutRecoveryMs] after it. A swipe is at least [uppercutSwipePx] up,
  /// mostly vertical, within [uppercutSwipeMs].
  static const double uppercutPowerCost = 25;
  static const int uppercutTaps = 4;
  static const double uppercutRecoveryMs = 900;
  static const double uppercutSwipePx = 60;
  static const double uppercutSwipeMs = 400;

  /// A block held when the tell begins lands this long before the beat, as a
  /// good (never perfect) block.
  static const double heldBlockLeadMs = 100;

  /// Offsets tried, late by this many ms, to find a block of a wanted quality.
  static const List<double> autoOffsetsMs = <double>[0, 25, 50, 75, 100, 130, 160, 200];

  /// Sound and effect rates for fast tapping, in milliseconds.
  static const double tapSoundGapMs = 90;
  static const double tapEffectGapMs = 110;

  /// Footwork: how far the boxers sway, step in on a punch and are pushed back,
  /// as a share of the figure's height.
  static const double swayShare = 0.045;
  static const double stepInShare = 0.11;
  static const double pushBackShare = 0.09;
  static const double hitKnockShare = 0.16;
  static const double approachShare = 0.12;

  /// The wait before the first telegraph, and after a corner, ten-count or pause.
  static const double resumeLeadMs = 700;

  // Animation, in milliseconds.
  static const double poseBlendMs = 120;
  static const double poseHoldMs = 320;
  static const double staggerMs = 520;
  static const double hitMs = 380;
  static const double lungeMs = 180;
  static const double flinchMs = 260;
  static const double impactMs = 280;
  static const double starsMs = 700;
  static const double defeatLiftMs = 600;

  /// How long a knocked-out foe lies on the canvas before the bout ends.
  static const double koLieMs = 3600;

  /// How long a foe who will get back up lies there first.
  static const double riseLieMs = 1700;

  /// How long the player is seen falling before the count panel opens.
  static const int downViewMs = 1300;
  static const double riseMs = 900;

  /// With Reduce Motion, effects become a flash of this length with no movement.
  static const double reducedFlashMs = 200;

  // Layout, as fractions of the scene size.
  static const double floorY = 0.82;
  static const double playerX = 0.26;
  static const double shadowX = 0.74;
  static const double figureHeight = 0.52;

  /// The figures never grow wider than this share of the scene's width, and
  /// stand this many figure heights apart so their gloves reach.
  static const double figureMaxWidth = 0.46;
  static const double separation = 0.84;

  // Sound ids, played through the audio port. The files are in assets/audio.
  static const String soundTell = 'tell';
  static const String soundHit = 'hit';
  static const String soundPerfect = 'perfect';
  static const String soundGuard = 'guard';
  static const String soundSlip = 'slip';
  static const String soundDown = 'down';
  static const String soundDefeat = 'defeat';
  static const String soundTellHeavy = 'tell_heavy';
  static const String soundTellFlurry = 'tell_flurry';
  static const String soundCount = 'count';
  static const String soundBell = 'bell';
  static const String soundWin = 'win';
  static const String soundLose = 'lose';
  static const String soundMusic = 'music';
  static const String soundPunch = 'punch';
  static const String soundHitTaken = 'hit_taken';
  static const String soundSuper = 'super';
  static const String soundGuardUp = 'guard_up';
  static const String soundCrowd = 'crowd';
  static const String soundHit2 = 'hit2';
  static const String soundHit3 = 'hit3';
  static const String soundGrunt = 'grunt';
  static const String soundCheer = 'cheer';
  static const String soundGasp = 'gasp';
  static const String refFight = 'ref_fight';
  static const String refKnockout = 'ref_knockout';

  /// The referee counting: index 0 is "one".
  static const List<String> refCount = <String>[
    'ref_one', 'ref_two', 'ref_three', 'ref_four', 'ref_five',
    'ref_six', 'ref_seven', 'ref_eight', 'ref_nine', 'ref_ten',
  ];
  static const List<String> _hits = <String>[soundHit, soundHit2, soundHit3];
  static int _hitCycle = 0;

  /// Lands rotate through three hit sounds so a long fight never sounds looped.
  static String nextHitSound() => _hits[_hitCycle++ % _hits.length];
  /// Loaded up front: the sounds a fight needs at once. (Loading every sound at
  /// once stalled the platform audio engine and froze the app, so the rest load
  /// the first time they are needed; that first play is skipped, later ones play.)
  static const List<String> allSounds = <String>[
    soundTell,
    soundTellHeavy,
    soundTellFlurry,
    soundHit,
    soundHit2,
    soundHit3,
    soundPunch,
    soundHitTaken,
    soundGrunt,
    soundPerfect,
    soundGuard,
    soundGuardUp,
    soundSlip,
    soundDown,
    soundCount,
    soundBell,
    refFight,
    refKnockout,
    soundMusic,
  ];

  /// Loaded on first use: results jingles, crowd, the big super move, and the
  /// referee's count (the ten-count screen loads that one when it opens).
  static const List<String> lateSounds = <String>[
    soundWin,
    soundLose,
    soundDefeat,
    soundSuper,
    soundCrowd,
    soundCheer,
    soundGasp,
    ...refCount,
  ];

  /// The tell's sound by move. A fake and a bait sound like the strike they
  /// imitate, so the ear cannot give them away any more than the eye can.
  static String tellSound(MoveKind kind) => switch (kind) {
        MoveKind.heavy => soundTellHeavy,
        MoveKind.flurry => soundTellFlurry,
        MoveKind.strike || MoveKind.ping || MoveKind.fake || MoveKind.bait || MoveKind.drain => soundTell,
      };
}
