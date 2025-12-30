import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PomodoroMode { focus, breakTime }

class PomodoroSettings {
  PomodoroSettings({
    required this.focusMinutes,
    required this.breakMinutes,
    required this.alertSound,
  });

  final int focusMinutes;
  final int breakMinutes;
  final bool alertSound;

  int get focusSeconds => focusMinutes * 60;
  int get breakSeconds => breakMinutes * 60;

  PomodoroSettings copyWith({
    int? focusMinutes,
    int? breakMinutes,
    bool? alertSound,
  }) {
    return PomodoroSettings(
      focusMinutes: focusMinutes ?? this.focusMinutes,
      breakMinutes: breakMinutes ?? this.breakMinutes,
      alertSound: alertSound ?? this.alertSound,
    );
  }
}

class PomodoroState {
  PomodoroState({
    required this.running,
    required this.mode,
    required this.remainingSeconds,
    required this.endAtMs,
  });

  final bool running;
  final PomodoroMode mode;
  final int remainingSeconds;
  final int? endAtMs;

  PomodoroState copyWith({
    bool? running,
    PomodoroMode? mode,
    int? remainingSeconds,
    int? endAtMs,
  }) {
    return PomodoroState(
      running: running ?? this.running,
      mode: mode ?? this.mode,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      endAtMs: endAtMs,
    );
  }
}

class PomodoroController extends ChangeNotifier {
  static const _stateKey = 'intelliplan:pomodoroState';
  static const _focusMinutesKey = 'intelliplan:pomodoroFocusMinutes';
  static const _breakMinutesKey = 'intelliplan:pomodoroShortBreakMinutes';
  static const _alertSoundKey = 'intelliplan:pomodoroAlertSound';

  PomodoroController();

  PomodoroSettings _settings = PomodoroSettings(
    focusMinutes: 25,
    breakMinutes: 5,
    alertSound: true,
  );

  PomodoroState _state = PomodoroState(
    running: false,
    mode: PomodoroMode.focus,
    remainingSeconds: 25 * 60,
    endAtMs: null,
  );

  Timer? _ticker;
  SharedPreferences? _prefs;

  PomodoroSettings get settings => _settings;
  PomodoroState get state => _state;

  int get totalSeconds => _state.mode == PomodoroMode.focus
      ? _settings.focusSeconds
      : _settings.breakSeconds;

  int get remainingSeconds {
    if (!_state.running || _state.endAtMs == null) {
      return _state.remainingSeconds;
    }
    final msLeft = _state.endAtMs! - DateTime.now().millisecondsSinceEpoch;
    final secondsLeft = (msLeft / 1000).ceil();
    return secondsLeft < 0 ? 0 : secondsLeft;
  }

  double get progress {
    final total = totalSeconds;
    if (total <= 0) return 0;
    return 1 - (remainingSeconds / total);
  }

  String get modeLabel =>
      _state.mode == PomodoroMode.focus ? 'Focus' : 'Short Break';

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _settings = _loadSettings(_prefs!);
    _state = _loadState(_prefs!, _settings);
    _ensureTicker();
    notifyListeners();
  }

  void toggleRunning() {
    final remaining = remainingSeconds;
    if (_state.running) {
      _state = PomodoroState(
        running: false,
        mode: _state.mode,
        remainingSeconds: remaining,
        endAtMs: null,
      );
    } else {
      final dur = remaining > 0 ? remaining : totalSeconds;
      _state = PomodoroState(
        running: true,
        mode: _state.mode,
        remainingSeconds: dur,
        endAtMs: DateTime.now().millisecondsSinceEpoch + dur * 1000,
      );
    }
    _saveState();
    _ensureTicker();
    notifyListeners();
  }

  void reset() {
    _state = PomodoroState(
      running: false,
      mode: PomodoroMode.focus,
      remainingSeconds: _settings.focusSeconds,
      endAtMs: null,
    );
    _saveState();
    _ensureTicker();
    notifyListeners();
  }

  Future<void> saveSettings(PomodoroSettings next) async {
    _settings = next;
    await _saveSettings();
    if (!_state.running) {
      final snap = _state.mode == PomodoroMode.focus
          ? _settings.focusSeconds
          : _settings.breakSeconds;
      _state = PomodoroState(
        running: false,
        mode: _state.mode,
        remainingSeconds: snap,
        endAtMs: null,
      );
      _saveState();
    }

    notifyListeners();
  }

  void _ensureTicker() {
    if (_state.running) {
      _ticker ??= Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => _tick(),
      );
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _tick() {
    final rem = remainingSeconds;
    if (!_state.running) return;

    if (rem > 0) {
      _state = PomodoroState(
        running: true,
        mode: _state.mode,
        remainingSeconds: rem,
        endAtMs: _state.endAtMs,
      );
      _saveState();
      notifyListeners();
      return;
    }

    if (_settings.alertSound) {
      SystemSound.play(SystemSoundType.alert);
    }

    final nextMode = _state.mode == PomodoroMode.focus
        ? PomodoroMode.breakTime
        : PomodoroMode.focus;
    final nextDuration = nextMode == PomodoroMode.focus
        ? _settings.focusSeconds
        : _settings.breakSeconds;

    _state = PomodoroState(
      running: true,
      mode: nextMode,
      remainingSeconds: nextDuration,
      endAtMs: DateTime.now().millisecondsSinceEpoch + nextDuration * 1000,
    );

    _saveState();
    notifyListeners();
  }

  PomodoroSettings _loadSettings(SharedPreferences prefs) {
    final focus =
        int.tryParse(prefs.getString(_focusMinutesKey) ?? '') ??
        prefs.getInt(_focusMinutesKey) ??
        25;
    final brk =
        int.tryParse(prefs.getString(_breakMinutesKey) ?? '') ??
        prefs.getInt(_breakMinutesKey) ??
        5;

    final rawAlert = prefs.get(_alertSoundKey);
    final alert = switch (rawAlert) {
      null => true,
      bool v => v,
      int v => v == 1,
      String v =>
        v == '1' ||
            v.toLowerCase() == 'true' ||
            v.toLowerCase() == 'on' ||
            v.toLowerCase() == 'yes',
      _ => true,
    };

    return PomodoroSettings(
      focusMinutes: focus > 0 ? focus : 25,
      breakMinutes: brk > 0 ? brk : 5,
      alertSound: alert,
    );
  }

  PomodoroState _loadState(SharedPreferences prefs, PomodoroSettings settings) {
    final raw = prefs.getString(_stateKey);
    Map<String, dynamic>? json;
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) json = decoded.cast<String, dynamic>();
      } catch (_) {
        json = null;
      }
    }

    final running = (json?['running'] == true);
    final modeStr = (json?['mode'] as String?) ?? 'focus';
    final mode = modeStr == 'break'
        ? PomodoroMode.breakTime
        : PomodoroMode.focus;

    final remaining = int.tryParse('${json?['remainingSeconds'] ?? ''}') ?? 0;
    final endAtMs = int.tryParse('${json?['endAtMs'] ?? ''}');

    var normalizedRemaining = remaining < 0 ? 0 : remaining;
    final baseDuration = mode == PomodoroMode.focus
        ? settings.focusSeconds
        : settings.breakSeconds;

    if (!running && normalizedRemaining <= 0) {
      normalizedRemaining = baseDuration;
    }

    return PomodoroState(
      running: running,
      mode: mode,
      remainingSeconds: normalizedRemaining,
      endAtMs: running ? endAtMs : null,
    );
  }

  Future<void> _saveSettings() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.setString(_focusMinutesKey, _settings.focusMinutes.toString());
    await prefs.setString(_breakMinutesKey, _settings.breakMinutes.toString());
    await prefs.setString(_alertSoundKey, _settings.alertSound ? '1' : '0');
  }

  void _saveState() {
    final prefs = _prefs;
    if (prefs == null) return;

    final map = {
      'running': _state.running,
      'mode': _state.mode == PomodoroMode.focus ? 'focus' : 'break',
      'remainingSeconds': remainingSeconds,
      'endAtMs': _state.running ? _state.endAtMs : null,
    };
    prefs.setString(_stateKey, jsonEncode(map));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _ticker = null;
    super.dispose();
  }
}
