import 'package:rest_timer_sample/rest_timer.dart';
import 'package:test/test.dart';

void main() {
  // A fixed "now" in UTC. Tests move time by adding to it, never by waiting.
  final t0 = DateTime.utc(2026, 1, 15, 18, 0, 0);
  DateTime at(int seconds, [int millis = 0]) =>
      t0.add(Duration(seconds: seconds, milliseconds: millis));
  const ninety = Duration(seconds: 90);

  group('start', () {
    test('stores the end time, not a countdown', () {
      final timer = RestTimer.start(ninety, t0);
      expect(timer.endsAt, at(90));
      expect(timer.total, ninety);
    });

    test('rejects zero and negative durations', () {
      expect(() => RestTimer.start(Duration.zero, t0), throwsArgumentError);
      expect(
        () => RestTimer.start(const Duration(seconds: -5), t0),
        throwsArgumentError,
      );
    });
  });

  group('remaining', () {
    test('is derived from the wall clock', () {
      final timer = RestTimer.start(ninety, t0);
      expect(timer.remaining(t0), ninety);
      expect(timer.remaining(at(30)), const Duration(seconds: 60));
      expect(timer.remaining(at(89, 500)), const Duration(milliseconds: 500));
    });

    test('is the same however many ticks were missed', () {
      final timer = RestTimer.start(ninety, t0);
      // Reading it every second or only once gives the same answer.
      for (var s = 0; s < 45; s++) {
        timer.remaining(at(s));
      }
      expect(timer.remaining(at(45)), const Duration(seconds: 45));
      expect(
        RestTimer.start(ninety, t0).remaining(at(45)),
        const Duration(seconds: 45),
      );
    });

    test('never goes negative', () {
      final timer = RestTimer.start(ninety, t0);
      expect(timer.remaining(at(500)), Duration.zero);
    });

    test('never exceeds the full rest if the clock moves backwards', () {
      final timer = RestTimer.start(ninety, t0);
      expect(timer.remaining(at(-600)), ninety);
    });

    test('idle and finished timers have nothing left', () {
      expect(const RestTimer.idle().remaining(t0), Duration.zero);
      expect(
        FinishedTimer(finishedAt: t0, total: ninety).remaining(at(10)),
        Duration.zero,
      );
    });
  });

  group('progress', () {
    test('runs from 0 to 1', () {
      final timer = RestTimer.start(ninety, t0);
      expect(timer.progress(t0), 0);
      expect(timer.progress(at(45)), closeTo(0.5, 1e-9));
      expect(timer.progress(at(90)), 1);
      expect(timer.progress(at(200)), 1);
    });

    test('is 0 for idle and 1 for finished', () {
      expect(const RestTimer.idle().progress(t0), 0);
      expect(FinishedTimer(finishedAt: t0, total: ninety).progress(t0), 1);
    });
  });

  group('reconcile', () {
    test('leaves a running timer alone before the deadline', () {
      final timer = RestTimer.start(ninety, t0);
      final update = timer.reconcile(at(60));
      expect(update.timer, same(timer));
      expect(update.justFinished, isFalse);
    });

    test('finishes exactly at the deadline', () {
      final update = RestTimer.start(ninety, t0).reconcile(at(90));
      expect(update.timer, isA<FinishedTimer>());
      expect(update.justFinished, isTrue);
    });

    test('deadline passed while suspended: finishes at the real deadline', () {
      // Wrist dropped at 10 s, app woke up 5 minutes later.
      final update = RestTimer.start(ninety, t0).reconcile(at(310));
      final finished = update.timer as FinishedTimer;
      expect(update.justFinished, isTrue);
      expect(finished.finishedAt, at(90));
      expect(finished.overdueBy(at(310)), const Duration(seconds: 220));
    });

    test('reports completion only once', () {
      final first = RestTimer.start(ninety, t0).reconcile(at(120));
      final second = first.timer.reconcile(at(121));
      expect(first.justFinished, isTrue);
      expect(second.justFinished, isFalse);
      expect(second.timer, first.timer);
    });

    test('does nothing to idle or paused timers', () {
      const idle = RestTimer.idle();
      expect(idle.reconcile(at(999)).justFinished, isFalse);
      const paused = PausedTimer(left: Duration(seconds: 30), total: ninety);
      final update = paused.reconcile(at(999));
      expect(update.timer, same(paused));
      expect(update.justFinished, isFalse);
    });
  });

  group('pause and resume', () {
    test('pausing freezes the remaining time', () {
      final paused = RestTimer.start(ninety, t0).pause(at(30)) as PausedTimer;
      expect(paused.left, const Duration(seconds: 60));
      // Time passing while paused does not change anything.
      expect(paused.remaining(at(3600)), const Duration(seconds: 60));
    });

    test('resuming continues from the time that was left', () {
      final paused = RestTimer.start(ninety, t0).pause(at(30)) as PausedTimer;
      final resumed = paused.resume(at(600));
      expect(resumed.endsAt, at(660));
      expect(resumed.remaining(at(630)), const Duration(seconds: 30));
      expect(resumed.total, ninety);
    });

    test('pausing after the deadline finishes instead', () {
      final result = RestTimer.start(ninety, t0).pause(at(100));
      expect(result, FinishedTimer(finishedAt: at(90), total: ninety));
    });
  });

  group('extend', () {
    test('adds time to a running rest', () {
      final timer =
          RestTimer.start(
                ninety,
                t0,
              ).extend(const Duration(seconds: 30), at(10))
              as RunningTimer;
      expect(timer.endsAt, at(120));
      expect(timer.total, const Duration(seconds: 120));
    });

    test('a negative value shortens the rest', () {
      final timer =
          RestTimer.start(
                ninety,
                t0,
              ).extend(const Duration(seconds: -15), at(10))
              as RunningTimer;
      expect(timer.endsAt, at(75));
      expect(timer.total, const Duration(seconds: 75));
    });

    test('shortening past now finishes the rest now', () {
      final result = RestTimer.start(
        ninety,
        t0,
      ).extend(const Duration(seconds: -60), at(40));
      expect(result, FinishedTimer(finishedAt: at(40), total: ninety));
    });

    test('extending after the deadline does not revive the rest', () {
      final result = RestTimer.start(
        ninety,
        t0,
      ).extend(const Duration(seconds: 30), at(95));
      expect(result, FinishedTimer(finishedAt: at(90), total: ninety));
    });
  });

  test('skip returns an idle timer from any state', () {
    expect(RestTimer.start(ninety, t0).skip(), const RestTimer.idle());
    expect(
      const PausedTimer(left: Duration(seconds: 5), total: ninety).skip(),
      const RestTimer.idle(),
    );
  });

  group('persistence', () {
    test('a running timer is saved as its end time', () {
      final json = RestTimer.start(ninety, t0).toJson();
      expect(json['state'], 'running');
      expect(json['endsAtMs'], at(90).millisecondsSinceEpoch);
      expect(json.containsKey('secondsLeft'), isFalse);
    });

    test('a timer restored after the app was killed is still correct', () {
      final saved = RestTimer.start(ninety, t0).toJson();
      // App killed at 20 s, relaunched at 50 s.
      final restored = RestTimer.fromJson(saved);
      expect(restored.remaining(at(50)), const Duration(seconds: 40));
    });

    test('restored after the deadline, it completes on reconcile', () {
      final restored = RestTimer.fromJson(RestTimer.start(ninety, t0).toJson());
      final update = restored.reconcile(at(400));
      expect(update.justFinished, isTrue);
      expect((update.timer as FinishedTimer).finishedAt, at(90));
    });

    test('every state round-trips', () {
      final timers = <RestTimer>[
        const RestTimer.idle(),
        RestTimer.start(ninety, t0),
        const PausedTimer(left: Duration(seconds: 42), total: ninety),
        FinishedTimer(finishedAt: at(90), total: ninety),
      ];
      for (final timer in timers) {
        expect(RestTimer.fromJson(timer.toJson()), timer, reason: '$timer');
      }
    });

    test('broken data restores an idle timer instead of throwing', () {
      expect(RestTimer.fromJson({}), const RestTimer.idle());
      expect(
        RestTimer.fromJson({'state': 'running', 'totalMs': 'oops'}),
        const RestTimer.idle(),
      );
      expect(
        RestTimer.fromJson({'state': 'running', 'totalMs': 90000}),
        const RestTimer.idle(),
      );
      expect(
        RestTimer.fromJson({'state': 'time-travel', 'totalMs': 1}),
        const RestTimer.idle(),
      );
    });

    test('a local start time is stored as the same instant in UTC', () {
      final local = DateTime(2026, 1, 15, 23, 30);
      final json = RestTimer.start(ninety, local).toJson();
      final restored = RestTimer.fromJson(json) as RunningTimer;
      expect(restored.endsAt.isAtSameMomentAs(local.add(ninety)), isTrue);
    });
  });

  group('formatRemaining', () {
    test('formats minutes and seconds', () {
      expect(formatRemaining(ninety), '1:30');
      expect(formatRemaining(const Duration(seconds: 5)), '0:05');
      expect(formatRemaining(const Duration(minutes: 12)), '12:00');
    });

    test('rounds up so 0:00 means the rest is really over', () {
      expect(formatRemaining(const Duration(milliseconds: 1)), '0:01');
      expect(formatRemaining(const Duration(milliseconds: 59001)), '1:00');
      expect(formatRemaining(Duration.zero), '0:00');
      expect(formatRemaining(const Duration(seconds: -3)), '0:00');
    });
  });
}
