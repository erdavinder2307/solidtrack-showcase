/// A rest timer that cannot freeze.
///
/// Phones suspend apps. A watch suspends an app the moment the wrist drops.
/// A timer that counts down by subtracting one second per tick stops while the
/// app is suspended and resumes later as if no time had passed.
///
/// This model never counts ticks. A running timer stores only the absolute
/// moment it ends, and everything else is derived from the wall clock:
///
/// ```text
/// remaining = endsAt - now
/// ```
///
/// A UI ticker (for example a one-second periodic timer) is only a trigger to
/// redraw. Missing a tick, or a thousand ticks, changes nothing.
///
/// Every method takes `now` explicitly, so the model has no hidden clock and
/// is trivial to test.
library;

/// The state of a rest timer. Immutable: every action returns a new value.
sealed class RestTimer {
  const RestTimer();

  /// A timer that has not been started.
  const factory RestTimer.idle() = IdleTimer;

  /// Starts a rest of [duration] at [now].
  ///
  /// Throws [ArgumentError] if [duration] is zero or negative.
  static RunningTimer start(Duration duration, DateTime now) {
    if (duration <= Duration.zero) {
      throw ArgumentError.value(duration, 'duration', 'must be positive');
    }
    return RunningTimer(endsAt: now.add(duration), total: duration);
  }

  /// Time left at [now]. Never negative, never more than the full rest.
  Duration remaining(DateTime now);

  /// Share of the rest already done at [now], from 0.0 to 1.0.
  double progress(DateTime now);

  /// Brings the timer up to date with [now].
  ///
  /// Call this on every redraw and, above all, when the app returns to the
  /// foreground. If the deadline passed while the app was suspended, the
  /// result is a [FinishedTimer] and [RestTimerUpdate.justFinished] is true
  /// exactly once, so completion logic (a sound, a haptic, logging) still runs.
  RestTimerUpdate reconcile(DateTime now) => RestTimerUpdate(this);

  /// Stops the rest early. The result is idle.
  RestTimer skip() => const IdleTimer();

  /// Serialises the timer so it survives the app being killed.
  ///
  /// A running timer is stored as its end time, never as "seconds left".
  Map<String, Object> toJson();

  /// Restores a timer saved with [toJson].
  ///
  /// Unknown or malformed data restores an idle timer instead of throwing:
  /// a broken saved rest timer must never stop the app from starting.
  static RestTimer fromJson(Map<String, Object?> json) {
    try {
      final total = Duration(milliseconds: json['totalMs'] as int);
      switch (json['state']) {
        case 'running':
          return RunningTimer(
            endsAt: DateTime.fromMillisecondsSinceEpoch(
              json['endsAtMs'] as int,
              isUtc: true,
            ),
            total: total,
          );
        case 'paused':
          return PausedTimer(
            left: Duration(milliseconds: json['leftMs'] as int),
            total: total,
          );
        case 'finished':
          return FinishedTimer(
            finishedAt: DateTime.fromMillisecondsSinceEpoch(
              json['finishedAtMs'] as int,
              isUtc: true,
            ),
            total: total,
          );
      }
    } on Object {
      // Fall through to idle.
    }
    return const IdleTimer();
  }
}

/// No rest in progress.
final class IdleTimer extends RestTimer {
  const IdleTimer();

  @override
  Duration remaining(DateTime now) => Duration.zero;

  @override
  double progress(DateTime now) => 0;

  @override
  Map<String, Object> toJson() => {'state': 'idle', 'totalMs': 0};

  @override
  bool operator ==(Object other) => other is IdleTimer;

  @override
  int get hashCode => (IdleTimer).hashCode;

  @override
  String toString() => 'IdleTimer()';
}

/// A rest counting down to [endsAt].
final class RunningTimer extends RestTimer {
  const RunningTimer({required this.endsAt, required this.total});

  /// The absolute moment the rest ends. The only time value stored.
  final DateTime endsAt;

  /// The full length of the rest, including any extensions.
  final Duration total;

  @override
  Duration remaining(DateTime now) {
    final left = endsAt.difference(now);
    if (left <= Duration.zero) return Duration.zero;
    // If the device clock was moved backwards, do not show more than the
    // full rest.
    return left > total ? total : left;
  }

  @override
  double progress(DateTime now) {
    if (total == Duration.zero) return 1;
    final done = 1 - remaining(now).inMicroseconds / total.inMicroseconds;
    return done.clamp(0.0, 1.0);
  }

  /// Whether the deadline has passed at [now].
  bool isDue(DateTime now) => !now.isBefore(endsAt);

  @override
  RestTimerUpdate reconcile(DateTime now) {
    if (!isDue(now)) return RestTimerUpdate(this);
    // Finished at the real deadline, not at the moment we noticed.
    return RestTimerUpdate(
      FinishedTimer(finishedAt: endsAt, total: total),
      justFinished: true,
    );
  }

  /// Freezes the remaining time. A paused rest does not run down.
  ///
  /// If the deadline has already passed, the rest is finished instead.
  RestTimer pause(DateTime now) {
    if (isDue(now)) return FinishedTimer(finishedAt: endsAt, total: total);
    return PausedTimer(left: remaining(now), total: total);
  }

  /// Adds [by] to the rest (use a negative value to shorten it).
  ///
  /// If the new end is not in the future, the rest finishes at [now].
  RestTimer extend(Duration by, DateTime now) {
    if (isDue(now)) return FinishedTimer(finishedAt: endsAt, total: total);
    final newEnd = endsAt.add(by);
    final newTotal = total + by;
    if (!newEnd.isAfter(now) || newTotal <= Duration.zero) {
      return FinishedTimer(finishedAt: now, total: total);
    }
    return RunningTimer(endsAt: newEnd, total: newTotal);
  }

  @override
  Map<String, Object> toJson() => {
    'state': 'running',
    'endsAtMs': endsAt.toUtc().millisecondsSinceEpoch,
    'totalMs': total.inMilliseconds,
  };

  @override
  bool operator ==(Object other) =>
      other is RunningTimer &&
      other.endsAt.isAtSameMomentAs(endsAt) &&
      other.total == total;

  @override
  int get hashCode => Object.hash(endsAt.microsecondsSinceEpoch, total);

  @override
  String toString() => 'RunningTimer(endsAt: $endsAt, total: $total)';
}

/// A rest on hold with [left] still to go.
final class PausedTimer extends RestTimer {
  const PausedTimer({required this.left, required this.total});

  /// Time left when the rest was paused.
  final Duration left;

  /// The full length of the rest.
  final Duration total;

  @override
  Duration remaining(DateTime now) => left;

  @override
  double progress(DateTime now) {
    if (total == Duration.zero) return 1;
    return (1 - left.inMicroseconds / total.inMicroseconds).clamp(0.0, 1.0);
  }

  /// Continues the rest from [now] with the time that was left.
  RunningTimer resume(DateTime now) =>
      RunningTimer(endsAt: now.add(left), total: total);

  @override
  Map<String, Object> toJson() => {
    'state': 'paused',
    'leftMs': left.inMilliseconds,
    'totalMs': total.inMilliseconds,
  };

  @override
  bool operator ==(Object other) =>
      other is PausedTimer && other.left == left && other.total == total;

  @override
  int get hashCode => Object.hash(left, total);

  @override
  String toString() => 'PausedTimer(left: $left, total: $total)';
}

/// A rest that has ended.
final class FinishedTimer extends RestTimer {
  const FinishedTimer({required this.finishedAt, required this.total});

  /// When the rest actually ended (the deadline, even if the app was asleep).
  final DateTime finishedAt;

  /// The full length of the rest.
  final Duration total;

  @override
  Duration remaining(DateTime now) => Duration.zero;

  @override
  double progress(DateTime now) => 1;

  /// How long ago the rest ended, for messages such as "Rest ended 2 min ago".
  Duration overdueBy(DateTime now) {
    final d = now.difference(finishedAt);
    return d.isNegative ? Duration.zero : d;
  }

  @override
  Map<String, Object> toJson() => {
    'state': 'finished',
    'finishedAtMs': finishedAt.toUtc().millisecondsSinceEpoch,
    'totalMs': total.inMilliseconds,
  };

  @override
  bool operator ==(Object other) =>
      other is FinishedTimer &&
      other.finishedAt.isAtSameMomentAs(finishedAt) &&
      other.total == total;

  @override
  int get hashCode => Object.hash(finishedAt.microsecondsSinceEpoch, total);

  @override
  String toString() => 'FinishedTimer(finishedAt: $finishedAt, total: $total)';
}

/// The result of [RestTimer.reconcile].
final class RestTimerUpdate {
  const RestTimerUpdate(this.timer, {this.justFinished = false});

  /// The timer, up to date with the clock.
  final RestTimer timer;

  /// True only on the reconcile that moved the timer from running to finished.
  final bool justFinished;
}

/// Formats [d] as `m:ss`, rounding up to the next whole second.
///
/// Rounding up means the display reads `0:01` until the rest is really over,
/// and `0:00` only when it is.
String formatRemaining(Duration d) {
  if (d <= Duration.zero) return '0:00';
  final totalSeconds = (d.inMicroseconds + 999999) ~/ 1000000;
  final minutes = totalSeconds ~/ 60;
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
