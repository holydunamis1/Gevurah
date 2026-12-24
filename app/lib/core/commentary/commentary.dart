/// The moments of a bout the commentator can call. Each has a few wordings (see
/// `commentary_lines.dart`); the engine only picks which moment to voice and
/// which wording, never the words.
enum CommentaryMoment {
  roundStart,
  windUp,
  perfectBlock,
  combo,
  superPunch,
  hurt,
  weightThree,
  weightHalf,
  weightQuarter,
  uppercutLanded,
  blocked,
  lastSeconds,
  foeDown,
  playerDown,
  getUp,
  roundEnd,
  win,
  loss,
}

/// How many wordings every moment has.
const int commentaryVariants = 2;

/// One line chosen to be voiced.
class CommentaryLine {
  const CommentaryLine(this.moment, this.variant);

  final CommentaryMoment moment;
  final int variant;
}

/// Decides which calls are voiced so the commentary stays a few good lines and
/// never turns into noise: a minimum gap between lines, a longer wait before the
/// same moment is called again, and a call that is more important than the one
/// being said may cut in. Pure Dart; time is passed in, so it is testable.
class CommentaryEngine {
  CommentaryEngine({this.minGapMs = 3500, this.repeatGapMs = 12000});

  /// Shortest time between two spoken lines.
  final double minGapMs;

  /// Shortest time before the same moment is called again.
  final double repeatGapMs;

  double _lastAt = -1e12;
  int _lastPriority = 0;
  final Map<CommentaryMoment, double> _lastOf = <CommentaryMoment, double>{};
  final Map<CommentaryMoment, int> _turn = <CommentaryMoment, int>{};

  /// Higher cuts in on lower. Knockouts and results beat everything.
  static int priorityOf(CommentaryMoment m) {
    switch (m) {
      case CommentaryMoment.win:
      case CommentaryMoment.loss:
      case CommentaryMoment.foeDown:
      case CommentaryMoment.playerDown:
        return 3;
      case CommentaryMoment.superPunch:
      case CommentaryMoment.getUp:
      case CommentaryMoment.roundEnd:
      case CommentaryMoment.weightQuarter:
      case CommentaryMoment.uppercutLanded:
      case CommentaryMoment.lastSeconds:
        return 2;
      case CommentaryMoment.roundStart:
      case CommentaryMoment.windUp:
      case CommentaryMoment.perfectBlock:
      case CommentaryMoment.combo:
      case CommentaryMoment.hurt:
      case CommentaryMoment.weightThree:
      case CommentaryMoment.weightHalf:
      case CommentaryMoment.blocked:
        return 1;
    }
  }

  /// The line to voice for [moment] at [nowMs], or null to stay quiet.
  CommentaryLine? offer(CommentaryMoment moment, double nowMs) {
    final int priority = priorityOf(moment);
    final double sinceLast = nowMs - _lastAt;
    final double? same = _lastOf[moment];
    if (same != null && nowMs - same < repeatGapMs && priority < 3) {
      return null;
    }
    if (sinceLast < minGapMs && priority <= _lastPriority) {
      return null;
    }
    _lastAt = nowMs;
    _lastPriority = priority;
    _lastOf[moment] = nowMs;
    final int turn = _turn[moment] ?? 0;
    _turn[moment] = turn + 1;
    return CommentaryLine(moment, turn % commentaryVariants);
  }

  /// Forgets everything (a new bout).
  void reset() {
    _lastAt = -1e12;
    _lastPriority = 0;
    _lastOf.clear();
    _turn.clear();
  }
}
