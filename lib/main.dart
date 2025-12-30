import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/api_client.dart';
import 'providers/task_providers.dart';
import 'repositories/intelliplan_repository.dart';
import 'screens/home_shell.dart';
import 'services/pomodoro_controller.dart';

void main() {
  runApp(const IntelliPlanApp());
}

class IntelliPlanApp extends StatefulWidget {
  const IntelliPlanApp({super.key, this.skipSessionCheck = false});

  final bool skipSessionCheck;

  @override
  State<IntelliPlanApp> createState() => _IntelliPlanAppState();
}

class _IntelliPlanAppState extends State<IntelliPlanApp> {
  late final ApiClient _api;
  late final IntelliPlanRepository _repo;
  late final PomodoroController _pomodoro;
  bool _initializing = true;

  @override
  void initState() {
    super.initState();
    _api = ApiClient();
    _repo = IntelliPlanRepository(_api);
    _pomodoro = PomodoroController();
    if (widget.skipSessionCheck) {
      _initializing = false;
    } else {
      _init();
    }
  }

  Future<void> _init() async {
    try {
      await _pomodoro.init();
    } catch (_) {}

    if (!mounted) return;
    setState(() => _initializing = false);
  }

  @override
  void dispose() {
    _pomodoro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [repoProvider.overrideWithValue(_repo)],
      child: MaterialApp(
        title: 'IntelliPlan',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
        home: widget.skipSessionCheck
            ? const Scaffold(body: SizedBox.shrink())
            : (_initializing
                  ? const Scaffold(
                      body: Center(child: CircularProgressIndicator()),
                    )
                  : HomeShell(
                      repo: _repo,
                      pomodoro: _pomodoro,
                      onLoggedOut: () {},
                    )),
      ),
    );
  }
}
