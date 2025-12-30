import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../repositories/intelliplan_repository.dart';
import '../services/pomodoro_controller.dart';
import 'calendar_screen.dart';
import 'classes_screen.dart';
import 'dashboard_screen_min.dart';
import 'exams_screen.dart';
import 'tasks_screen.dart';
import 'timer_settings_screen.dart';

enum HomeSection { dashboard, calendar, tasks, classes, exams, timerSettings }

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.repo,
    required this.pomodoro,
    required this.onLoggedOut,
  });

  final IntelliPlanRepository repo;
  final PomodoroController pomodoro;
  final VoidCallback onLoggedOut;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static final _timeFmt = DateFormat('h:mm a');
  static final _dateFmt = DateFormat('EEEE, MMMM d');

  HomeSection _section = HomeSection.dashboard;

  Timer? _clock;
  DateTime _now = DateTime.now();

  bool _activitiesExpanded = true;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _clock = null;
    super.dispose();
  }

  Future<void> _logout() async {
    await widget.repo.logout();
    widget.onLoggedOut();
  }

  void _go(HomeSection next) {
    setState(() => _section = next);
    Navigator.of(context).maybePop();
  }

  String get _title => switch (_section) {
    HomeSection.dashboard => 'Dashboard',
    HomeSection.calendar => 'Calendar',
    HomeSection.tasks => 'Tasks',
    HomeSection.classes => 'Classes',
    HomeSection.exams => 'Exams',
    HomeSection.timerSettings => 'Clock Timer',
  };

  Widget _buildBody() {
    return switch (_section) {
      HomeSection.dashboard => DashboardScreen(
        repo: widget.repo,
        pomodoro: widget.pomodoro,
        onOpenTimerSettings: () => _go(HomeSection.timerSettings),
      ),
      HomeSection.calendar => CalendarScreen(repo: widget.repo),
      HomeSection.tasks => TasksScreen(repo: widget.repo),
      HomeSection.classes => ClassesScreen(repo: widget.repo),
      HomeSection.exams => ExamsScreen(repo: widget.repo),
      HomeSection.timerSettings => TimerSettingsScreen(
        pomodoro: widget.pomodoro,
        onBackToDashboard: () => _go(HomeSection.dashboard),
      ),
    };
  }

  Widget _navButton({
    required ColorScheme cs,
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 12),
  }) {
    return Padding(
      padding: padding,
      child: Material(
        color: selected ? cs.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: selected ? cs.onPrimaryContainer : cs.onSurface,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check, size: 18, color: cs.onPrimaryContainer),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _wideSidebar(ColorScheme cs) {
    const sideWidth = 248.0;

    return Container(
      width: sideWidth,
      color: cs.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.school,
                      color: cs.onPrimaryContainer,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'IntelliPlan',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            _navButton(
              cs: cs,
              icon: Icons.dashboard_outlined,
              label: 'Dashboard',
              selected: _section == HomeSection.dashboard,
              onTap: () => _go(HomeSection.dashboard),
            ),
            const SizedBox(height: 6),
            _navButton(
              cs: cs,
              icon: Icons.calendar_month,
              label: 'Calendar',
              selected: _section == HomeSection.calendar,
              onTap: () => _go(HomeSection.calendar),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Activities',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _activitiesExpanded ? 'Collapse' : 'Expand',
                    onPressed: () => setState(
                      () => _activitiesExpanded = !_activitiesExpanded,
                    ),
                    icon: Icon(
                      _activitiesExpanded
                          ? Icons.expand_less
                          : Icons.expand_more,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (_activitiesExpanded) ...[
              _navButton(
                cs: cs,
                icon: Icons.checklist,
                label: 'Tasks',
                selected: _section == HomeSection.tasks,
                onTap: () => _go(HomeSection.tasks),
                padding: const EdgeInsets.fromLTRB(24, 0, 12, 0),
              ),
              const SizedBox(height: 6),
              _navButton(
                cs: cs,
                icon: Icons.assignment_outlined,
                label: 'Exams',
                selected: _section == HomeSection.exams,
                onTap: () => _go(HomeSection.exams),
                padding: const EdgeInsets.fromLTRB(24, 0, 12, 0),
              ),
              const SizedBox(height: 6),
              _navButton(
                cs: cs,
                icon: Icons.school_outlined,
                label: 'Classes',
                selected: _section == HomeSection.classes,
                onTap: () => _go(HomeSection.classes),
                padding: const EdgeInsets.fromLTRB(24, 0, 12, 0),
              ),
            ],
            const Spacer(),
            const Divider(height: 1),
            const SizedBox(height: 10),
            _navButton(
              cs: cs,
              icon: Icons.timer_outlined,
              label: 'Focus Timer',
              selected: _section == HomeSection.timerSettings,
              onTap: () => _go(HomeSection.timerSettings),
            ),
            const SizedBox(height: 6),
            _navButton(
              cs: cs,
              icon: Icons.logout,
              label: 'Log out',
              selected: false,
              onTap: _logout,
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _wideTopHeader(ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          Text(
            _timeFmt.format(_now),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(width: 14),
          Text(
            _dateFmt.format(_now),
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              setState(() {});
            },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => _go(HomeSection.timerSettings),
            icon: const Icon(Icons.settings),
          ),
          IconButton(
            tooltip: 'Account',
            onPressed: () {},
            icon: const Icon(Icons.person_outline),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;

        if (!wide) {
          return Scaffold(
            appBar: AppBar(
              title: Text(_title),
              actions: [
                IconButton(
                  tooltip: 'Settings',
                  onPressed: () => _go(HomeSection.timerSettings),
                  icon: const Icon(Icons.settings),
                ),
              ],
            ),
            drawer: Drawer(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  const DrawerHeader(child: Text('IntelliPlan')),
                  ListTile(
                    leading: const Icon(Icons.dashboard),
                    title: const Text('Dashboard'),
                    selected: _section == HomeSection.dashboard,
                    onTap: () => _go(HomeSection.dashboard),
                  ),
                  ListTile(
                    leading: const Icon(Icons.calendar_month),
                    title: const Text('Calendar'),
                    selected: _section == HomeSection.calendar,
                    onTap: () => _go(HomeSection.calendar),
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.checklist),
                    title: const Text('Tasks'),
                    selected: _section == HomeSection.tasks,
                    onTap: () => _go(HomeSection.tasks),
                  ),
                  ListTile(
                    leading: const Icon(Icons.school),
                    title: const Text('Classes'),
                    selected: _section == HomeSection.classes,
                    onTap: () => _go(HomeSection.classes),
                  ),
                  ListTile(
                    leading: const Icon(Icons.assignment),
                    title: const Text('Exams'),
                    selected: _section == HomeSection.exams,
                    onTap: () => _go(HomeSection.exams),
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.timer),
                    title: const Text('Clock Timer'),
                    selected: _section == HomeSection.timerSettings,
                    onTap: () => _go(HomeSection.timerSettings),
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.logout),
                    title: const Text('Log out'),
                    onTap: _logout,
                  ),
                ],
              ),
            ),
            body: _buildBody(),
          );
        }

        return Scaffold(
          body: Row(
            children: [
              _wideSidebar(cs),
              Expanded(
                child: Container(
                  color: cs.surfaceContainerLow,
                  child: Column(
                    children: [
                      _wideTopHeader(cs),
                      Expanded(child: _buildBody()),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
