import 'package:flutter/material.dart';

import '../services/pomodoro_controller.dart';

class TimerSettingsScreen extends StatefulWidget {
  const TimerSettingsScreen({
    super.key,
    required this.pomodoro,
    required this.onBackToDashboard,
  });

  final PomodoroController pomodoro;
  final VoidCallback onBackToDashboard;

  @override
  State<TimerSettingsScreen> createState() => _TimerSettingsScreenState();
}

class _TimerSettingsScreenState extends State<TimerSettingsScreen> {
  late PomodoroSettings _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.pomodoro.settings;
    widget.pomodoro.addListener(_onPomodoroChanged);
  }

  @override
  void dispose() {
    widget.pomodoro.removeListener(_onPomodoroChanged);
    super.dispose();
  }

  void _onPomodoroChanged() {
    if (!mounted) return;
    setState(() {});
  }

  String _mmss(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _save() async {
    await widget.pomodoro.saveSettings(_draft);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Saved.')));
  }

  void _cancel() {
    setState(() => _draft = widget.pomodoro.settings);
  }

  @override
  Widget build(BuildContext context) {
    final remaining = widget.pomodoro.remainingSeconds;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Focus timer settings',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),

        Center(
          child: SizedBox(
            width: 220,
            height: 220,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: widget.pomodoro.progress.clamp(0, 1),
                  strokeWidth: 10,
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.pomodoro.modeLabel,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    Text(
                      _mmss(remaining),
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Back to dashboard',
              onPressed: widget.onBackToDashboard,
              icon: const Icon(Icons.keyboard_return),
            ),
            const SizedBox(width: 12),
            FilledButton(
              onPressed: widget.pomodoro.toggleRunning,
              child: Text(widget.pomodoro.state.running ? '⏸' : '▶'),
            ),
            const SizedBox(width: 12),
            IconButton(
              tooltip: 'Reset',
              onPressed: widget.pomodoro.reset,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),

        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  key: ValueKey(_draft.focusMinutes),
                  initialValue: _draft.focusMinutes,
                  decoration: const InputDecoration(labelText: 'Focus Time'),
                  items: const [15, 20, 25, 30, 45, 60]
                      .map(
                        (m) => DropdownMenuItem(
                          value: m,
                          child: Text('$m Minutes'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _draft = _draft.copyWith(focusMinutes: v));
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  key: ValueKey(_draft.breakMinutes),
                  initialValue: _draft.breakMinutes,
                  decoration: const InputDecoration(labelText: 'Short Break'),
                  items: const [3, 5, 10, 15]
                      .map(
                        (m) => DropdownMenuItem(
                          value: m,
                          child: Text('$m Minutes'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _draft = _draft.copyWith(breakMinutes: v));
                  },
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Alert Sound'),
                  subtitle: const Text('Play a sound when the timer switches'),
                  value: _draft.alertSound,
                  onChanged: (v) =>
                      setState(() => _draft = _draft.copyWith(alertSound: v)),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    TextButton(onPressed: _cancel, child: const Text('Cancel')),
                    const Spacer(),
                    ElevatedButton(onPressed: _save, child: const Text('Save')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
