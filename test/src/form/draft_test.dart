// A multi-step onboarding form that survives an app restart.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:advanced_forms/advanced_forms.dart';
import 'package:collection/collection.dart';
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
  group('valuesToJson', () {
    test(
      'is plain JSON, nested by subform, without fields that have no key',
      () {
        final json = filled_().valuesToJson();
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

    test('a section that is switched off is not saved, nor a removed one', () {
      final form = filled_()..type.select(AccountType.personal);
      expect(form.value.subforms, isNot(contains(form.company)));
      expect(form.valuesToJson().containsKey('company'), isFalse);

      // The form kept its values, so they are saved again once it is back.
      form.type.select(AccountType.company);
      expect(form.valuesToJson()['company'], {
        'companyName': 'LeanCode',
        'taxId': '123',
      });

      form.removeSubform(form.profile);
      expect(form.valuesToJson().containsKey('profile'), isFalse);
    });

    test('a name alone saves nothing: it is only a label', () {
      final form = AdvancedFormController()
        ..registerFields([
          AdvancedTextFieldController<String>(
            name: 'password',
            initialValue: 'hunter2',
          ),
        ]);
      expect(form.valuesToJson(), isEmpty);
    });

    test('a subform added without a key is left out', () {
      final inner = AdvancedFormController()
        ..registerFields([AdvancedTextFieldController<String>(jsonKey: 'x')]);
      final form = AdvancedFormController()..addSubform(inner);
      expect(form.valuesToJson(), isEmpty);
    });

    test('two children with one key throw', () {
      final form = AdvancedFormController()
        ..registerFields([
          AdvancedTextFieldController<String>(jsonKey: 'a'),
          AdvancedTextFieldController<String>(jsonKey: 'a'),
        ]);
      expect(form.valuesToJson, throwsStateError);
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
        form.valuesToJson,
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

  group('restoreValues', () {
    test('a fresh form gets every value back after a restart', () {
      final saved = jsonEncode(filled_().valuesToJson());

      // ---- the app was killed here ----
      final form = OnboardingForm()..restoreValues(jsonDecode(saved));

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
      expect(form.valuesToJson(), jsonDecode(saved));
    });

    test('restored fields show no errors and count as untouched', () async {
      final form = OnboardingForm()
        ..restoreValues({
          'email': '',
          'profile': {'firstName': ''},
        });
      expect(form.value.validationErrors, isEmpty);
      await form.email.handleUnfocus();
      await form.profile.firstName.handleUnfocus();
      expect(form.value.validationErrors, isEmpty);
      expect(form.value.wasModified, isFalse);

      form.restoreValues({'email': 'a@b.c'});
      expect(form.value.wasModified, isTrue);
    });

    test('a draft from an older app never throws', () {
      final reported = <Object>[];
      final previous = FlutterError.onError;
      FlutterError.onError = (details) => reported.add(details.exception);
      addTearDown(() => FlutterError.onError = previous);

      final form = OnboardingForm()
        ..restoreValues({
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
      // The choice is gone: nothing is selected, not the initial value.
      expect(form.type.fieldValue, isNull);
      expect(form.newsletter.fieldValue, isFalse);
      expect(form.profile.firstName.fieldValue, 'Jan');
      expect(form.profile.birthDate.fieldValue, isNull);
      expect(form.profile.interests.fieldValue, {Interest.music});
      // Nothing was attached that the draft did not ask for.
      expect(form.value.subforms, isNot(contains(form.company)));
      // What the codec threw is reported in debug, once.
      expect(reported.single, isFormatException);
    });

    test('a draft that came back whole gives back the same JSON', () {
      const equality = DeepCollectionEquality();
      final whole = jsonDecode(jsonEncode(filled_().valuesToJson()));
      final form = OnboardingForm()..restoreValues(whole);
      expect(equality.equals(form.valuesToJson(), whole), isTrue);

      final partly = {...whole as Map<String, dynamic>, 'email': 42};
      final other = OnboardingForm()..restoreValues(partly);
      expect(equality.equals(other.valuesToJson(), partly), isFalse);
    });

    test('what is not a map is ignored', () {
      final form = OnboardingForm()..email.prefill('kept');
      <Object?>[null, 'x', 7, <Object?>[], true].forEach(form.restoreValues);
      expect(form.email.fieldValue, 'kept');
    });

    test('a missing key keeps what the field has', () {
      final form = OnboardingForm()
        ..email.prefill('from@server.com')
        ..restoreValues({'newsletter': true});
      expect(form.email.fieldValue, 'from@server.com');
      expect(form.newsletter.fieldValue, isTrue);
    });

    test('a section switched on by another subform is restored too', () {
      OuterForm build() => OuterForm();
      final first = build();
      first.settings.wantsExtras.setValue(true);
      first.extras.note.setValue('hello');
      final saved = jsonEncode(first.valuesToJson());

      final second = build()..restoreValues(jsonDecode(saved));
      expect(second.value.subforms, contains(second.extras));
      expect(second.extras.note.fieldValue, 'hello');
    });
  });

  group('autosave', () {
    test('writes after every change, also from a subform', () async {
      final form = OnboardingForm();
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add);

      form.email.setValue('a');
      await Future<void>.delayed(Duration.zero);
      form.profile.firstName.setValue('J');
      await Future<void>.delayed(Duration.zero);

      expect(writes, hasLength(2));
      expect(writes.last['email'], 'a');
      expect((writes.last['profile']! as Map)['firstName'], 'J');
    });

    test(
        'leaves out a section that goes off, and holds what a relation '
        'changed in it once it is back', () async {
      final form = SignupForm();
      addTearDown(form.dispose);
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add);
      form.company.taxId.setValue('PL123');
      await Future<void>.delayed(Duration.zero);

      form.isCompany.setValue(false);
      await Future<void>.delayed(Duration.zero);

      expect(writes.last, {'isCompany': false});

      form.isCompany.setValue(true);
      await Future<void>.delayed(Duration.zero);

      expect((writes.last['company']! as Map)['taxId'], '');
      expect(writes.last, form.valuesToJson());
    });

    test('writes the changes of a reset, or of a restore, once', () async {
      final form = filled_();
      addTearDown(form.dispose);
      final saved = jsonEncode(form.valuesToJson());
      final writes = <Map<String, Object?>>[];
      form
        ..autosave(writes.add)
        ..resetAll();
      await Future<void>.delayed(Duration.zero);
      expect(writes.single['email'], '');
      expect(writes.single, form.valuesToJson());

      form.restoreValues(jsonDecode(saved));
      await Future<void>.delayed(Duration.zero);
      expect(writes, hasLength(2));
      expect(writes.last, jsonDecode(saved));
    });

    test('a change made just before dispose is written by it', () async {
      final form = OnboardingForm();
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add);
      form.email.setValue('a');
      form.dispose();
      expect(writes.single['email'], 'a');

      await Future<void>.delayed(Duration.zero);
      expect(writes, hasLength(1));
    });

    test('stopping drops the write of a change just made', () async {
      final form = OnboardingForm();
      addTearDown(form.dispose);
      final writes = <Object?>[];
      final stop = form.autosave(writes.add);
      form.email.setValue('a');
      await stop();
      await Future<void>.delayed(Duration.zero);
      expect(writes, isEmpty);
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
      await stop();
      form.dispose();
      await t.pump(const Duration(seconds: 2));
      expect(writes, isEmpty);
    });

    test('an async save writes one at a time, the newest values last',
        () async {
      final form = OnboardingForm();
      addTearDown(form.dispose);
      final started = <Object?>[];
      final ends = <Completer<void>>[];
      form.autosave((json) {
        started.add(json['email']);
        final end = Completer<void>();
        ends.add(end);
        return end.future;
      });

      for (final email in ['a', 'ab', 'abc']) {
        form.email.setValue(email);
        await Future<void>.delayed(Duration.zero);
      }
      // The first is in progress; of the others, only the newest waits.
      expect(started, ['a']);

      ends.single.complete();
      await Future<void>.delayed(Duration.zero);
      expect(started, ['a', 'abc']);
    });

    test('what an async save throws is reported, and the next write goes on',
        () async {
      final reported = <FlutterErrorDetails>[];
      final previous = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);
      final form = OnboardingForm();
      addTearDown(form.dispose);
      final written = <Object?>[];
      form.autosave((json) async {
        await null;
        if (json['email'] == 'a') {
          throw const FileSystemException('disk full');
        }
        written.add(json['email']);
      });

      form.email.setValue('a');
      await Future<void>.delayed(Duration.zero);
      form.email.setValue('ab');
      await Future<void>.delayed(Duration.zero);

      expect(reported.single.exception, isA<FileSystemException>());
      expect(reported.single.library, 'advanced_forms');
      expect(written, ['ab']);
    });

    test('stopping drops a waiting write and waits for the one in progress',
        () async {
      final form = OnboardingForm();
      addTearDown(form.dispose);
      final started = <Object?>[];
      final end = Completer<void>();
      final stop = form.autosave((json) {
        started.add(json['email']);
        return end.future;
      });
      form.email.setValue('a');
      await Future<void>.delayed(Duration.zero);
      form.email.setValue('ab');
      await Future<void>.delayed(Duration.zero);

      var stopped = false;
      unawaited(stop().then((_) => stopped = true));
      await Future<void>.delayed(Duration.zero);
      expect(stopped, isFalse);

      end.complete();
      await Future<void>.delayed(Duration.zero);
      expect(stopped, isTrue);
      expect(started, ['a']);
    });

    testWidgets('a write waiting on dispose lands after the one in progress', (
      t,
    ) async {
      final form = OnboardingForm();
      final started = <Object?>[];
      final ends = <Completer<void>>[];
      final stop = form.autosave(
        (json) {
          started.add(json['email']);
          final end = Completer<void>();
          ends.add(end);
          return end.future;
        },
        debounce: const Duration(milliseconds: 300),
      );
      form.email.setValue('a');
      await t.pump(const Duration(milliseconds: 300));
      form.email.setValue('ab');
      form.dispose();
      expect(started, ['a']);

      ends.single.complete();
      await t.pump();
      expect(started, ['a', 'ab']);

      // The stop function waits for that last write too.
      var stopped = false;
      unawaited(stop().then((_) => stopped = true));
      await t.pump();
      expect(stopped, isFalse);
      ends.last.complete();
      await t.pump();
      expect(stopped, isTrue);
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

// A company section that starts on, and the app's own rule: a person keeps no
// company's tax id. The relation is added after the form wired its fields, so
// it hears a switch after the form does.
class SignupForm extends AdvancedFormController {
  SignupForm() {
    registerFields([isCompany]);
    addSubform(
      company,
      jsonKey: 'company',
      enabled: () => isCompany.fieldValue,
    );
    addRelation(isCompany, (on) => on, (on) {
      if (!on) {
        company.taxId.setValue('');
      }
    });
  }

  final isCompany = AdvancedBooleanFieldController<String>(
    jsonKey: 'isCompany',
    initialValue: true,
  );
  final company = CompanyForm();
}
