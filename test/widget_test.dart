import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_management/meal_home.dart';
import 'package:meal_management/meal_service.dart';

class TestMealService implements MealService {
  bool on = false;
  MealSource source = MealSource.schedule;
  Set<int> schedule = {1, 3};
  Duration untilCutoff = const Duration(minutes: 15);
  bool admin = true;

  @override
  Future<OfficeMeals> load() async => OfficeMeals(
    date: '2026-12-01',
    untilCutoff: untilCutoff,
    admin: admin,
    mine: MealChoice(on, source),
    schedule: schedule,
    roster: [RosterMeal('person', 'Ayesha', MealChoice(on, source))],
  );

  @override
  Future<void> setMeal(String date, bool on, {String? memberId}) async {
    expect(date, '2026-12-01');
    this.on = on;
    source = memberId == null ? MealSource.member : MealSource.admin;
  }

  @override
  Future<void> setSchedule(String date, Set<int> days) async {
    schedule = {...days};
  }
}

void main() {
  Future<void> open(WidgetTester tester, TestMealService service) async {
    await tester.pumpWidget(MaterialApp(home: MealHome(service: service)));
    await tester.pumpAndSettle();
  }

  testWidgets('today switch updates the admin count and admin override wins', (
    tester,
  ) async {
    final service = TestMealService();
    await open(tester, service);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.text('On · Changed for today'), findsOneWidget);

    await tester.tap(find.text('Admin'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 1'), findsOneWidget);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.text('0 / 1'), findsOneWidget);

    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Off · Set by admin'), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
      isNull,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('members can save weekdays after the daily switch locks', (
    tester,
  ) async {
    final service = TestMealService()
      ..admin = false
      ..untilCutoff = Duration.zero;
    await open(tester, service);
    expect(find.text('Admin'), findsNothing);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
      isNull,
    );

    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save schedule'));
    await tester.pumpAndSettle();
    expect(service.schedule, {1, 2, 3});
    expect(service.on, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
