import 'dart:convert';

import 'package:advanced_forms_example/screens/step_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  testWidgets('the wizard comes back as it was after the app is killed', (
    tester,
  ) async {
    final first = StepFormController(preferences: preferences);
    first.account.email.setValue('jane@email.com');
    first.account.password.setValue('supersecret');
    await tester.runAsync(first.next); // async email check
    first.address.country.select(Country.spain);
    first.address.city.setValue('Madrid');
    first.address.needsInvoice.setValue(true);
    await tester.runAsync(first.next);
    first.invoice.companyName.setValue('LeanCode');

    // The app goes to the background within the debounce window and is
    // killed there: no dispose, nothing else runs.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final stored = preferences.getString('step-form-draft')!;
    expect(stored, isNot(contains('supersecret')));

    final second = StepFormController(preferences: preferences);
    addTearDown(second.dispose);
    expect(second.account.email.fieldValue, 'jane@email.com');
    expect(second.account.password.fieldValue, '');
    expect(second.address.country.fieldValue, Country.spain);
    // Not wiped by the "another country clears the city" relation.
    expect(second.address.city.fieldValue, 'Madrid');
    expect(second.activeSteps, contains(second.invoice));
    expect(second.invoice.companyName.fieldValue, 'LeanCode');
    expect(second.currentStep, second.invoice);
    expect(second.value.validationErrors, isEmpty);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    first.dispose();
  });

  testWidgets('a submitted wizard leaves no draft behind', (tester) async {
    final form = StepFormController(preferences: preferences);
    form.account.email.setValue('jane@email.com');
    form.account.password.setValue('supersecret');
    form.address.country.select(Country.spain);
    form.address.city.setValue('Madrid');
    form.confirm.acceptTerms.setValue(true);

    expect(await tester.runAsync(form.submit), isTrue);
    form.dispose();
    await tester.pump(const Duration(seconds: 1));

    expect(preferences.getString('step-form-draft'), isNull);
  });

  testWidgets('walking back after a submit does not bring the draft back', (
    tester,
  ) async {
    final form = StepFormController(preferences: preferences);
    addTearDown(form.dispose);
    form.account.email.setValue('jane@email.com');
    form.account.password.setValue('supersecret');
    await tester.runAsync(form.next); // async email check
    form.address.country.select(Country.spain);
    form.address.city.setValue('Madrid');
    await tester.runAsync(form.next);
    form.confirm.acceptTerms.setValue(true);

    expect(await tester.runAsync(form.submit), isTrue);
    form.back();

    expect(form.currentStep, form.address);
    expect(preferences.getString('step-form-draft'), isNull);
  });

  testWidgets('the screen reads the draft from the preferences above it', (
    tester,
  ) async {
    await preferences.setString(
      'step-form-draft',
      jsonEncode({
        'step': 0,
        'form': {
          'account': {'email': 'jane@email.com'},
        },
      }),
    );

    await tester.pumpWidget(
      Provider.value(
        value: preferences,
        child: const MaterialApp(home: StepFormScreen()),
      ),
    );

    expect(find.text('jane@email.com'), findsOneWidget);
  });

  test('a draft that is not what this version writes is ignored', () {
    preferences.setString(
      'step-form-draft',
      jsonEncode({
        'step': 99,
        'form': {
          'account': {'email': 7},
          'address': {'country': 'atlantis', 'needsInvoice': 'yes'},
          'gone': true,
        },
      }),
    );
    final form = StepFormController(preferences: preferences);
    addTearDown(form.dispose);
    expect(form.account.email.fieldValue, '');
    expect(form.address.country.fieldValue, isNull);
    // A step this version does not have: the wizard starts at the first.
    expect(form.currentIndex, 0);
  });

  test('a draft without a step still fills the form', () {
    preferences.setString(
      'step-form-draft',
      jsonEncode({
        'form': {
          'account': {'email': 'jane@email.com'},
        },
      }),
    );
    final form = StepFormController(preferences: preferences);
    addTearDown(form.dispose);
    expect(form.account.email.fieldValue, 'jane@email.com');
    expect(form.currentIndex, 0);
  });
}
