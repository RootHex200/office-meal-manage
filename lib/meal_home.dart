import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:material_ui/material_ui.dart';

import 'meal_service.dart';

enum _Screen { today, schedule, admin }

class MealHome extends StatefulWidget {
  const MealHome({
    super.key,
    required this.service,
    this.onSignOut,
    this.sessionError,
  });

  final MealService service;
  final Future<void> Function()? onSignOut;
  final String? sessionError;

  @override
  State<MealHome> createState() => _MealHomeState();
}

class _MealHomeState extends State<MealHome> with WidgetsBindingObserver {
  static const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  OfficeMeals? _meals;
  _Screen _screen = _Screen.today;
  Set<int>? _draft;
  Timer? _poll;
  Timer? _cutoff;
  bool _open = false;
  int _readGeneration = 0;
  bool _loading = false;
  bool _writing = false;
  bool _foreground = true;
  String? _loadError;
  String? _writeError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _cutoff?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      setState(() => _open = false);
      unawaited(_refresh());
    }
  }

  String _message(Object error, String fallback) =>
      error is FirebaseFunctionsException
      ? error.message ?? fallback
      : fallback;

  Future<void> _refresh({bool afterWrite = false}) async {
    if (!_foreground || _loading || (_writing && !afterWrite)) return;
    _loading = true;
    final generation = ++_readGeneration;
    final elapsed = Stopwatch()..start();
    try {
      final meals = await widget.service.load();
      if (!mounted || generation != _readGeneration) return;
      _cutoff?.cancel();
      final remaining = meals.untilCutoff - elapsed.elapsed;
      setState(() {
        if (_meals?.date != meals.date) _draft = null;
        _meals = meals;
        _loadError = null;
        _open = remaining > Duration.zero;
        if (!meals.admin && _screen == _Screen.admin) _screen = _Screen.today;
      });
      if (_open) {
        _cutoff = Timer(remaining, () {
          if (mounted) setState(() => _open = false);
        });
      }
    } catch (error) {
      if (mounted && generation == _readGeneration) {
        setState(() {
          _open = false;
          _loadError = _message(
            error,
            'Could not refresh. Check your connection.',
          );
          if (error is FirebaseFunctionsException &&
              (error.code == 'permission-denied' ||
                  error.code == 'unauthenticated')) {
            _meals = null;
            _draft = null;
            _screen = _Screen.today;
          }
        });
      }
    } finally {
      if (generation == _readGeneration) _loading = false;
    }
  }

  Future<void> _save(
    Future<void> Function() action, {
    bool schedule = false,
  }) async {
    if (_writing || _loadError != null) return;
    _readGeneration++;
    _loading = false;
    setState(() {
      _writing = true;
      _writeError = null;
    });
    try {
      await action();
      if (schedule && mounted) setState(() => _draft = null);
    } catch (error) {
      if (mounted) {
        setState(
          () => _writeError = _message(error, 'Could not save. Try again.'),
        );
      }
    } finally {
      await _refresh(afterWrite: true);
      if (mounted) setState(() => _writing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final meals = _meals;
    final errors = [widget.sessionError, _loadError, _writeError].nonNulls;
    return Scaffold(
      appBar: AppBar(
        leading: const Icon(Icons.room_service_outlined),
        title: const Text('Office Meals'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: widget.onSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: meals == null && errors.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      for (final error in errors)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            error,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      if (_loadError != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton(
                            onPressed: _refresh,
                            child: const Text('Retry'),
                          ),
                        ),
                      if (meals != null) ...[
                        SegmentedButton<_Screen>(
                          segments: [
                            const ButtonSegment(
                              value: _Screen.today,
                              label: Text('Today'),
                            ),
                            const ButtonSegment(
                              value: _Screen.schedule,
                              label: Text('Schedule'),
                            ),
                            if (meals.admin)
                              const ButtonSegment(
                                value: _Screen.admin,
                                label: Text('Admin'),
                              ),
                          ],
                          selected: {_screen},
                          showSelectedIcon: false,
                          onSelectionChanged: (selection) =>
                              setState(() => _screen = selection.single),
                        ),
                        const SizedBox(height: 32),
                        ...switch (_screen) {
                          _Screen.today => _today(context, meals),
                          _Screen.schedule => _schedule(context, meals),
                          _Screen.admin => _admin(context, meals),
                        },
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  bool get _editable => !_writing && _loadError == null;

  List<Widget> _today(BuildContext context, OfficeMeals meals) {
    final text = Theme.of(context).textTheme;
    final date = DateTime.parse(meals.date);
    final dateLabel = MaterialLocalizations.of(context).formatFullDate(date);
    final status = switch (meals.mine.source) {
      MealSource.admin => 'Set by admin',
      MealSource.member => 'Changed for today',
      MealSource.schedule => 'From your weekly schedule',
    };
    return [
      Text(dateLabel, textAlign: TextAlign.center, style: text.titleLarge),
      const SizedBox(height: 8),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '08:30 AM',
          style: text.displayLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
      ),
      Text(
        _open
            ? 'Daily cutoff · Dhaka time'
            : 'Member changes closed · Dhaka time',
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 28),
      Card(
        child: SwitchListTile(
          secondary: const Icon(Icons.restaurant),
          title: const Text('Today’s meal'),
          subtitle: Text('${meals.mine.on ? 'On' : 'Off'} · $status'),
          value: meals.mine.on,
          onChanged: _editable && _open && meals.mine.source != MealSource.admin
              ? (on) => _save(() => widget.service.setMeal(meals.date, on))
              : null,
        ),
      ),
    ];
  }

  List<Widget> _schedule(BuildContext context, OfficeMeals meals) {
    final selected = _draft ?? meals.schedule;
    return [
      Text('Weekly schedule', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      const Text('Choose your usual meal days. Changes apply from tomorrow.'),
      const SizedBox(height: 18),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var index = 0; index < days.length; index++)
            FilterChip(
              label: Text(days[index]),
              selected: selected.contains(index + 1),
              onSelected: _editable
                  ? (on) {
                      setState(() {
                        final updated = {...selected};
                        if (on) {
                          updated.add(index + 1);
                        } else {
                          updated.remove(index + 1);
                        }
                        _draft = updated;
                      });
                    }
                  : null,
            ),
        ],
      ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: !_editable || _draft == null
            ? null
            : () => _save(
                () => widget.service.setSchedule(meals.date, selected),
                schedule: true,
              ),
        child: const Text('Save schedule'),
      ),
    ];
  }

  List<Widget> _admin(BuildContext context, OfficeMeals meals) {
    final count = meals.roster.where((member) => member.choice.on).length;
    return [
      Card(
        child: ListTile(
          leading: const Icon(Icons.restaurant),
          title: Text(
            '$count / ${meals.roster.length}',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          subtitle: const Text('Meals on today'),
        ),
      ),
      const SizedBox(height: 20),
      Text('Members', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      for (final member in meals.roster)
        Card(
          child: SwitchListTile(
            title: Text(member.name),
            subtitle: Text(
              [
                member.choice.on ? 'On' : 'Off',
                if (member.choice.source == MealSource.admin) 'Admin override',
              ].join(' · '),
            ),
            value: member.choice.on,
            onChanged: _editable
                ? (on) => _save(
                    () => widget.service.setMeal(
                      meals.date,
                      on,
                      memberId: member.id,
                    ),
                  )
                : null,
          ),
        ),
    ];
  }
}
