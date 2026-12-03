# Wall-clock rest timer (sample module)

A small, dependency-free Dart model of a rest timer between sets that cannot freeze.

Phones suspend apps when they go to the background or the screen locks; a watch suspends an app
the moment the wrist drops. A timer that subtracts one second per tick stops while suspended and
then carries on as if no time had passed. This model never counts ticks:

- **A running timer stores only `endsAt`**, the absolute moment the rest ends.
  `remaining = endsAt - now`, computed every time it is read. A UI ticker only triggers a redraw.
- **Deadline passed while suspended**: `reconcile(now)` finishes the timer at the real deadline and
  reports `justFinished` exactly once, so the sound, haptic or log entry still happens.
- **Pause, resume, +/- time, skip**, as immutable state changes (a Dart 3 `sealed` class).
- **Clock moved backwards**: remaining time never exceeds the full rest.
- **Survives an app restart**: `toJson` saves the end time in UTC (never "seconds left");
  `fromJson` restores it, and broken saved data restores an idle timer instead of crashing.
- **No hidden clock**: every method takes `now`, so tests move time instead of waiting.

To alert the user while the app is suspended, an app also schedules an OS-level local notification
at `endsAt`; in-app code does not run while suspended. That part is platform code and is not here.

Written fresh for this showcase. It is not code from SolidTrack.

## Use

```dart
import 'package:rest_timer_sample/rest_timer.dart';

RestTimer timer = RestTimer.start(const Duration(seconds: 90), DateTime.now());

// On every redraw, and when the app returns to the foreground:
final update = timer.reconcile(DateTime.now());
timer = update.timer;
if (update.justFinished) {
  // play a sound, vibrate, log the rest
}
print(formatRemaining(timer.remaining(DateTime.now()))); // e.g. 1:05
```

## Test

Dart 3.8 or newer:

```bash
dart pub get
dart test
```

## Files

| File | What it is |
|---|---|
| `lib/rest_timer.dart` | The model: `RestTimer` (idle, running, paused, finished), `RestTimerUpdate`, `formatRemaining` |
| `test/rest_timer_test.dart` | 30 tests: wall-clock remaining, missed ticks, suspended deadline, pause/resume, extend, persistence, clock skew, formatting |
| `pubspec.yaml` | Package definition; the only dependency is `test`, for development |
| `analysis_options.yaml` | Strict analyzer settings |
