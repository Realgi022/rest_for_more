import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FocusSession {
  final DateTime endedAt;
  final int seconds;
  final bool completed;

  /// How long the session was meant to be. Null for sessions saved before
  /// this was tracked, so those cannot be resumed.
  final int? plannedSeconds;

  /// True once the rest of a stopped session was started again.
  final bool resumed;

  const FocusSession({
    required this.endedAt,
    required this.seconds,
    required this.completed,
    this.plannedSeconds,
    this.resumed = false,
  });

  /// Seconds that were still left when the session was stopped.
  int get remainingSeconds {
    final planned = plannedSeconds;
    if (planned == null) return 0;
    return planned > seconds ? planned - seconds : 0;
  }

  /// A stopped session can be continued as often as time is left.
  bool get canResume => !completed && remainingSeconds > 0;

  FocusSession copyWith({bool? resumed}) => FocusSession(
        endedAt: endedAt,
        seconds: seconds,
        completed: completed,
        plannedSeconds: plannedSeconds,
        resumed: resumed ?? this.resumed,
      );

  Map<String, Object?> toJson() => {
        'endedAt': endedAt.millisecondsSinceEpoch,
        'seconds': seconds,
        'completed': completed,
        'plannedSeconds': plannedSeconds,
        'resumed': resumed,
      };

  static FocusSession fromJson(Map<String, Object?> json) => FocusSession(
        endedAt: DateTime.fromMillisecondsSinceEpoch(json['endedAt'] as int),
        seconds: json['seconds'] as int,
        completed: json['completed'] as bool? ?? true,
        plannedSeconds: json['plannedSeconds'] as int?,
        resumed: json['resumed'] as bool? ?? false,
      );
}

final focusHistoryService = FocusHistoryService._();

class FocusHistoryService extends ChangeNotifier {
  static const _key = 'focus_history';
  static const _maxEntries = 100;

  FocusHistoryService._() {
    _ready = _load();
  }

  late final Future<void> _ready;
  final List<FocusSession> _sessions = [];

  List<FocusSession> get sessions => List.unmodifiable(_sessions);

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_key) ?? const <String>[];
    for (final item in saved) {
      try {
        _sessions.add(
          FocusSession.fromJson(
            Map<String, Object?>.from(jsonDecode(item) as Map),
          ),
        );
      } catch (_) {}
    }
    _sessions.sort((a, b) => b.endedAt.compareTo(a.endedAt));
    notifyListeners();
  }

  Future<void> record({
    required int seconds,
    required bool completed,
    int? plannedSeconds,
    FocusSession? replacing,
  }) async {
    if (seconds <= 0) return;
    await _ready;

    // Continuing a stopped session: its old line is replaced by the new one.
    if (replacing != null) {
      _sessions.removeWhere((s) => s.endedAt == replacing.endedAt);
    }

    _sessions.insert(
      0,
      FocusSession(
        endedAt: DateTime.now(),
        seconds: seconds,
        completed: completed,
        plannedSeconds: plannedSeconds,
      ),
    );
    if (_sessions.length > _maxEntries) {
      _sessions.removeRange(_maxEntries, _sessions.length);
    }
    notifyListeners();

    await _save();
  }

  /// Marks a stopped session as continued, so "Resume" is shown only once.
  Future<void> markResumed(FocusSession session) async {
    await _ready;

    final index = _sessions.indexWhere((s) => s.endedAt == session.endedAt);
    if (index == -1) return;

    _sessions[index] = _sessions[index].copyWith(resumed: true);
    notifyListeners();

    await _save();
  }

  /// Removes a session from the history (e.g. a stopped one the user will not resume).
  Future<void> remove(FocusSession session) async {
    await _ready;

    _sessions.removeWhere((s) => s.endedAt == session.endedAt);
    notifyListeners();

    await _save();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key,
      _sessions.map((s) => jsonEncode(s.toJson())).toList(),
    );
  }
}
