import 'package:cloud_functions/cloud_functions.dart';

enum MealSource { schedule, member, admin }

class MealChoice {
  const MealChoice(this.on, this.source);

  factory MealChoice.fromJson(Map<String, Object?> json) {
    return MealChoice(
      json['on'] as bool,
      MealSource.values.byName(json['source'] as String),
    );
  }

  final bool on;
  final MealSource source;
}

class RosterMeal {
  const RosterMeal(this.id, this.name, this.choice);

  factory RosterMeal.fromJson(Map<String, Object?> json) {
    return RosterMeal(
      json['id'] as String,
      json['name'] as String,
      MealChoice.fromJson(json),
    );
  }

  final String id;
  final String name;
  final MealChoice choice;
}

class OfficeMeals {
  const OfficeMeals({
    required this.date,
    required this.untilCutoff,
    required this.admin,
    required this.mine,
    required this.schedule,
    required this.roster,
  });

  factory OfficeMeals.fromJson(Map<String, Object?> json) {
    return OfficeMeals(
      date: json['date'] as String,
      untilCutoff: Duration(
        milliseconds: json['millisecondsUntilCutoff'] as int,
      ),
      admin: json['admin'] as bool,
      mine: MealChoice.fromJson(_map(json['mine'])),
      schedule: Set<int>.unmodifiable((json['schedule'] as List).cast<int>()),
      roster: List<RosterMeal>.unmodifiable(
        (json['roster'] as List).map(
          (member) => RosterMeal.fromJson(_map(member)),
        ),
      ),
    );
  }

  static Map<String, Object?> _map(Object? value) =>
      Map<String, Object?>.from(value as Map);

  final String date;
  final Duration untilCutoff;
  final bool admin;
  final MealChoice mine;
  final Set<int> schedule;
  final List<RosterMeal> roster;
}

abstract interface class MealService {
  Future<OfficeMeals> load();
  Future<void> setMeal(String date, bool on, {String? memberId});
  Future<void> setSchedule(String date, Set<int> days);
}

class FirebaseMealService implements MealService {
  final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'asia-south1',
  );

  @override
  Future<OfficeMeals> load() async {
    final response = await _functions.httpsCallable('getMeals').call();
    return OfficeMeals.fromJson(OfficeMeals._map(response.data));
  }

  @override
  Future<void> setMeal(String date, bool on, {String? memberId}) async {
    await _functions.httpsCallable('setMeal').call({
      'date': date,
      'on': on,
      if (memberId != null) ...{'target': memberId, 'override': true},
    });
  }

  @override
  Future<void> setSchedule(String date, Set<int> days) async {
    await _functions.httpsCallable('setSchedule').call({
      'date': date,
      'days': days.toList()..sort(),
    });
  }
}
