// A multi-step onboarding form that survives an app restart.
import 'dart:convert';

import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

enum AccountType { personal, company }

enum Interest { sport, music, travel }

// A codec as an app writes it: one class and its two converters.
class DateCodec extends Codec<DateTime?, Object?> {
  const DateCodec();

  @override
  Converter<DateTime?, Object?> get encoder => const _DateEncoder();

  @override
  Converter<Object?, DateTime?> get decoder => const _DateDecoder();
}

class _DateEncoder extends Converter<DateTime?, Object?> {
  const _DateEncoder();

  @override
  Object? convert(DateTime? input) => input?.toIso8601String();
}

class _DateDecoder extends Converter<Object?, DateTime?> {
  const _DateDecoder();

  @override
  DateTime? convert(Object? input) =>
      input == null ? null : DateTime.parse(input as String);
}

class CompanyForm extends AdvancedFormController {
  CompanyForm() {
    registerFields([companyName, taxId]);
  }

  final companyName = AdvancedTextFieldController<String>(
    jsonKey: 'companyName',
    validator: filled('required'),
  );
  final taxId = AdvancedTextFieldController<String>(jsonKey: 'taxId');
}

class ProfileForm extends AdvancedFormController {
  ProfileForm() {
    registerFields([firstName, birthDate, interests]);
  }

  final firstName = AdvancedTextFieldController<String>(
    jsonKey: 'firstName',
    validator: filled('required'),
  );
  final birthDate = AdvancedFieldController<DateTime?, String>(
    jsonKey: 'birthDate',
    initialValue: null,
    jsonCodec: const DateCodec(),
  );
  final interests = AdvancedMultiSelectFieldController<Interest, String>(
    jsonKey: 'interests',
    initialValue: {},
    options: Interest.values,
  );
}

class OnboardingForm extends AdvancedFormController {
  OnboardingForm() : super(validationMode: ValidationMode.onUnfocus) {
    registerFields([email, password, type, newsletter]);
    addSubform(profile, jsonKey: 'profile');
    addSubform(
      company,
      jsonKey: 'company',
      enabled: () => type.fieldValue == AccountType.company,
    );
  }

  final email = AdvancedTextFieldController<String>(
    jsonKey: 'email',
    validator: filled('required'),
  );
  // No jsonKey: a password never reaches the draft.
  final password = AdvancedTextFieldController<String>();
  final type = AdvancedSingleSelectFieldController<AccountType, String>(
    jsonKey: 'type',
    initialValue: AccountType.personal,
    options: AccountType.values,
  );
  final newsletter = AdvancedBooleanFieldController<String>(
    jsonKey: 'newsletter',
  );
  final profile = ProfileForm();
  final company = CompanyForm();
}

OnboardingForm filled_() {
  final form = OnboardingForm();
  form.email.setValue('jan@example.com');
  form.password.setValue('hunter2');
  form.type.select(AccountType.company);
  form.newsletter.setValue(true);
  form.profile.firstName.setValue('Jan');
  form.profile.birthDate.setValue(DateTime(1990, 5, 17));
  form.profile.interests
    ..addValue(Interest.music)
    ..addValue(Interest.travel);
  form.company.companyName.setValue('LeanCode');
  form.company.taxId.setValue('123');
  return form;
}

void main() {
  group('toJson', () {
    test(
      'is plain JSON, nested by subform, without fields that have no key',
      () {
        final json = filled_().toJson();
        expect(json, {
          'email': 'jan@example.com',
          'type': 'company',
          'newsletter': true,
          'profile': {
            'firstName': 'Jan',
            'birthDate': '1990-05-17T00:00:00.000',
            'interests': ['music', 'travel'],
          },
          'company': {'companyName': 'LeanCode', 'taxId': '123'},
        });
        expect(jsonEncode(json), isNot(contains('hunter2')));
      },
    );

    test('a section that is switched off is saved, a removed one is not', () {
      final form = filled_()..type.select(AccountType.personal);
      expect(form.value.subforms, isNot(contains(form.company)));
      expect(form.toJson()['company'], {
        'companyName': 'LeanCode',
        'taxId': '123',
      });

      form.removeSubform(form.profile);
      expect(form.toJson().containsKey('profile'), isFalse);
    });

    test('a name alone saves nothing: it is only a label', () {
      final form = AdvancedFormController()
        ..registerFields([
          AdvancedTextFieldController<String>(
            name: 'password',
            initialValue: 'hunter2',
          ),
        ]);
      expect(form.toJson(), isEmpty);
    });

    test('a subform added without a key is left out', () {
      final inner = AdvancedFormController()
        ..registerFields([AdvancedTextFieldController<String>(jsonKey: 'x')]);
      final form = AdvancedFormController()..addSubform(inner);
      expect(form.toJson(), isEmpty);
    });

    test('two children with one key throw', () {
      final form = AdvancedFormController()
        ..registerFields([
          AdvancedTextFieldController<String>(jsonKey: 'a'),
          AdvancedTextFieldController<String>(jsonKey: 'a'),
        ]);
      expect(form.toJson, throwsStateError);
    });

    test('a field whose value is not JSON says which field', () {
      final form = AdvancedFormController()
        ..registerFields([
          AdvancedFieldController<DateTime?, String>(
            jsonKey: 'birthDate',
            initialValue: DateTime(2000),
          ),
        ]);
      expect(
        form.toJson,
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(contains('birthDate'), contains('DateTime')),
          ),
        ),
      );
    });
  });

  group('restore', () {
    test('a fresh form gets every value back after a restart', () {
      final saved = jsonEncode(filled_().toJson());

      // ---- the app was killed here ----
      final form = OnboardingForm()..restore(jsonDecode(saved));

      expect(form.email.fieldValue, 'jan@example.com');
      expect(form.email.textController.text, 'jan@example.com');
      expect(form.password.fieldValue, '');
      expect(form.type.fieldValue, AccountType.company);
      expect(form.newsletter.fieldValue, isTrue);
      expect(form.profile.firstName.fieldValue, 'Jan');
      expect(form.profile.birthDate.fieldValue, DateTime(1990, 5, 17));
      expect(form.profile.interests.fieldValue, {
        Interest.music,
        Interest.travel,
      });
      // The section came back because `type` was restored first.
      expect(form.value.subforms, contains(form.company));
      expect(form.company.companyName.fieldValue, 'LeanCode');
      expect(form.toJson(), jsonDecode(saved));
    });

    test('restored fields show no errors and count as untouched', () async {
      final form = OnboardingForm()
        ..restore({
          'email': '',
          'profile': {'firstName': ''},
        });
      expect(form.value.validationErrors, isEmpty);
      await form.email.handleUnfocus();
      await form.profile.firstName.handleUnfocus();
      expect(form.value.validationErrors, isEmpty);
      expect(form.value.wasModified, isFalse);

      form.restore({'email': 'a@b.c'});
      expect(form.value.wasModified, isTrue);
    });

    test('a draft from an older app never throws', () {
      final reported = <Object>[];
      final previous = FlutterError.onError;
      FlutterError.onError = (details) => reported.add(details.exception);
      addTearDown(() => FlutterError.onError = previous);

      final form = OnboardingForm()
        ..restore({
          'email': 42, // was a number once
          'type': 'enterprise', // an enum value that is gone
          'newsletter': 'yes',
          'removedField': 'x',
          'profile': {
            'firstName': 'Jan',
            'birthDate': 'not a date', // the codec throws
            'interests': ['music', 'chess'],
          },
          'company': 'not a map',
        });

      expect(form.email.fieldValue, '');
      expect(form.type.fieldValue, AccountType.personal);
      expect(form.newsletter.fieldValue, isFalse);
      expect(form.profile.firstName.fieldValue, 'Jan');
      expect(form.profile.birthDate.fieldValue, isNull);
      expect(form.profile.interests.fieldValue, {Interest.music});
      // Nothing was attached that the draft did not ask for.
      expect(form.value.subforms, isNot(contains(form.company)));
      // What the codec threw is reported in debug, once.
      expect(reported.single, isFormatException);
    });

    test('what is not a map is ignored', () {
      final form = OnboardingForm()..email.prefill('kept');
      <Object?>[null, 'x', 7, <Object?>[], true].forEach(form.restore);
      expect(form.email.fieldValue, 'kept');
    });

    test('a missing key keeps what the field has', () {
      final form = OnboardingForm()
        ..email.prefill('from@server.com')
        ..restore({'newsletter': true});
      expect(form.email.fieldValue, 'from@server.com');
      expect(form.newsletter.fieldValue, isTrue);
    });

    test('a section switched on by another subform is restored too', () {
      OuterForm build() => OuterForm();
      final first = build();
      first.settings.wantsExtras.setValue(true);
      first.extras.note.setValue('hello');
      final saved = jsonEncode(first.toJson());

      final second = build()..restore(jsonDecode(saved));
      expect(second.value.subforms, contains(second.extras));
      expect(second.extras.note.fieldValue, 'hello');
    });
  });

  group('autosave', () {
    test('writes on every change, also from a subform', () {
      final form = OnboardingForm();
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add);

      form.email.setValue('a');
      form.profile.firstName.setValue('J');

      expect(writes, hasLength(2));
      expect(writes.last['email'], 'a');
      expect((writes.last['profile']! as Map)['firstName'], 'J');
    });

    test('works in a unit test that never started the binding', () {
      final form = OnboardingForm();
      final writes = <Object?>[];
      final stop = form.autosave(
        writes.add,
        debounce: const Duration(milliseconds: 1),
      );
      form.email.setValue('a');
      stop();
      form.dispose();
      expect(writes, isEmpty);
    });

    testWidgets('with a debounce, waits for the values to settle', (t) async {
      final form = OnboardingForm();
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add, debounce: const Duration(milliseconds: 300));

      form.email.setValue('a');
      await t.pump(const Duration(milliseconds: 200));
      form.email.setValue('ab');
      await t.pump(const Duration(milliseconds: 200));
      expect(writes, isEmpty);
      await t.pump(const Duration(milliseconds: 100));
      expect(writes.single['email'], 'ab');
      form.dispose();
    });

    testWidgets('a waiting write lands when the app goes to the background', (
      t,
    ) async {
      final form = OnboardingForm();
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add, debounce: const Duration(seconds: 1));

      form.email.setValue('typed just before the call came in');
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(writes.single['email'], 'typed just before the call came in');

      // Nothing is written twice.
      await t.pump(const Duration(seconds: 2));
      expect(writes, hasLength(1));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      form.dispose();
    });

    testWidgets('a waiting write lands on dispose', (t) async {
      final form = OnboardingForm();
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add, debounce: const Duration(seconds: 1));
      form.email.setValue('a');
      form.dispose();
      expect(writes.single['email'], 'a');
      await t.pump(const Duration(seconds: 2));
      expect(writes, hasLength(1));
    });

    testWidgets(
        'stopping drops a waiting write, so a deleted draft stays '
        'deleted', (t) async {
      final form = OnboardingForm();
      final writes = <Object?>[];
      final stop = form.autosave(
        writes.add,
        debounce: const Duration(seconds: 1),
      );
      form.email.setValue('a');
      stop();
      form.dispose();
      await t.pump(const Duration(seconds: 2));
      expect(writes, isEmpty);
    });
  });
}

class SettingsForm extends AdvancedFormController {
  SettingsForm() {
    registerFields([wantsExtras]);
  }

  final wantsExtras = AdvancedBooleanFieldController<String>(jsonKey: 'extras');
}

class ExtrasForm extends AdvancedFormController {
  ExtrasForm() {
    registerFields([note]);
  }

  final note = AdvancedTextFieldController<String>(jsonKey: 'note');
}

class OuterForm extends AdvancedFormController {
  OuterForm() {
    // `extras` is added first, so it is only attached once `settings` is read.
    addSubform(
      extras,
      jsonKey: 'extras',
      enabled: () => settings.wantsExtras.fieldValue,
    );
    addSubform(settings, jsonKey: 'settings');
  }

  final settings = SettingsForm();
  final extras = ExtrasForm();
}
