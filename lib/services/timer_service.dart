import 'dart:async';

import 'package:flutter/material.dart';

import '../models/mode_schedule.dart' show ModeId;
import 'focus_history_service.dart';
import 'notification_service.dart';

class FocusTimerService extends ChangeNotifier {
  FocusTimerService._();

  static final FocusTimerService instance = FocusTimerService._();

  int selectedHours = 0;
  int selectedMinutes = 0;
  int selectedSeconds = 0;

  Duration remaining = Duration.zero;
  Duration endTime = Duration.zero;

  Timer? _timer;
  int _session = 0;
  DateTime? _endTime;

  bool isRunning = false;
  bool isPaused = false;
  bool hasEnded = false;

  /// The mode that started the running timer (null for older sessions).
  ModeId? activeModeId;

  /// Set when a stopped session is being continued: the progress is added to
  /// that session instead of creating a second history line.
  FocusSession? _continuing;

  bool get timerStarted => isRunning || isPaused;

  Duration get elapsed {
    final done = selectedDuration - remaining;
    return done.isNegative ? Duration.zero : done;
  }

  Duration get selectedDuration {
    return Duration(
      hours: selectedHours,
      minutes: selectedMinutes,
      seconds: selectedSeconds,
    );
  }

  void setHours(int hours) {
    selectedHours = hours;
    notifyListeners();
  }

  void setMinutes(int minutes) {
    selectedMinutes = minutes;
    notifyListeners();
  }

  void setSeconds(int seconds) {
    selectedSeconds = seconds;
    notifyListeners();
  }

  void setDuration({
    required int hours,
    required int minutes,
    required int seconds,
  }) {
    selectedHours = hours;
    selectedMinutes = minutes;
    selectedSeconds = seconds;

    notifyListeners();
  }

  void startTimer({ModeId? modeId}) {
    final duration = selectedDuration;

    if (duration <= Duration.zero) {
      return;
    }

    activeModeId = modeId;
    _continuing = null;
    _session++;
    hasEnded = false;
    remaining = duration;

    _startCountdown();
  }

  void startWithDuration(
    Duration duration, {
    ModeId? modeId,
    FocusSession? continuing,
  }) {
    if (duration <= Duration.zero) {
      return;
    }

    activeModeId = modeId;
    _continuing = continuing;

    selectedHours = duration.inHours;
    selectedMinutes = duration.inMinutes.remainder(60);
    selectedSeconds = duration.inSeconds.remainder(60);
    _session++;
    hasEnded = false;
    remaining = duration;

    _startCountdown();
  }

  void _startCountdown() {
    final deadline = DateTime.now().add(remaining);
    _endTime = deadline;
    unawaited(NotificationService.scheduleTimerCompletion(deadline));

    isRunning = true;
    isPaused = false;

    _timer?.cancel();

    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final end = _endTime;

      if (end == null) return;

      final difference = end.difference(DateTime.now());

      if (difference <= Duration.zero) {
        remaining = Duration.zero;
        finishTimer();
        return;
      }

      remaining = difference;

      notifyListeners();
    });

    notifyListeners();
  }

  void pauseTimer() {
    unawaited(NotificationService.cancelTimerCompletion());
    if (_endTime != null) {
      remaining = _endTime!.difference(DateTime.now());

      if (remaining < Duration.zero) {
        remaining = Duration.zero;
      }
    }

    _timer?.cancel();
    _endTime = null;

    isRunning = false;
    isPaused = true;

    notifyListeners();
  }

  void resumeTimer() {
    if (!isPaused || remaining <= Duration.zero) {
      return;
    }

    _startCountdown();
  }

  Future<void> finishTimer() async {
    if (hasEnded) return;
    final session = _session;
    if (!hasEnded) {
      final before = _continuing;
      final planned = before?.plannedSeconds ?? selectedDuration.inSeconds;
      focusHistoryService.record(
        seconds: planned,
        completed: true,
        plannedSeconds: planned,
        replacing: before,
      );
      _continuing = null;
    }

    _timer?.cancel();
    _endTime = null;
    unawaited(NotificationService.notifyTimerCompleted());

    remaining = Duration.zero;

    hasEnded = true;

    notifyListeners();

    await Future.delayed(const Duration(seconds: 5));
    if (session != _session) return;

    isRunning = false;
    isPaused = false;
    hasEnded = false;
    activeModeId = null;

    notifyListeners();
  }

  void cancelTimer() {
    _session++;
    // Stopped early: keep it in history (ignore accidental taps under 5 seconds).
    // A continued session adds its new progress to its existing history entry.
    if (timerStarted && !hasEnded) {
      final done = elapsed;
      final before = _continuing;

      if (before != null) {
        if (done.inSeconds >= 1) {
          focusHistoryService.record(
            seconds: before.seconds + done.inSeconds,
            completed: false,
            plannedSeconds: before.plannedSeconds,
            replacing: before,
          );
        }
      } else if (done.inSeconds >= 5) {
        focusHistoryService.record(
          seconds: done.inSeconds,
          completed: false,
          plannedSeconds: selectedDuration.inSeconds,
        );
      }
    }
    _continuing = null;

    unawaited(NotificationService.cancelTimerCompletion());
    _timer?.cancel();
    _endTime = null;

    remaining = Duration.zero;

    isRunning = false;
    isPaused = false;
    hasEnded = false;
    activeModeId = null;

    notifyListeners();
  }
}
