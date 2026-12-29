// Drafts where the tree or the options are not all there when the draft is
// read: options that arrive later, relations between fields, a list of
// subforms.
import 'dart:async';
import 'dart:convert';

import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

class Country {
  const Country(this.code, this.label);
  final String code;
  final String label;
}

const poland = Country('PL', 'Poland');
const germany = Country('DE', 'Germany');
const france = Country('FR', 'France');

class MarketsForm extends AdvancedFormController {
  MarketsForm({Set<Country> initialValue = const {}})
      : markets = AdvancedMultiSelectFieldController<Country, String>(
          jsonKey: 'markets',
          initialValue: initialValue,
          options: const [poland, germany],
          toJson: (country) => country.code,
        ) {
    registerFields([markets]);
  }

  final AdvancedMultiSelectFieldController<Country, String> markets;
}

class CompanyForm extends AdvancedFormController {
  CompanyForm() {
    registerFields([country, markets, note]);
  }

  // The options come from the server, after the draft was read.
  final country = AdvancedSingleSelectFieldController<Country, String>(
    jsonKey: 'country',
    initialValue: null,
    options: const [],
    toJson: (country) => country.code,
  );
  final markets = AdvancedMultiSelectFieldController<Country, String>(
    jsonKey: 'markets',
    initialValue: {},
    options: const [],
    toJson: (country) => country.code,
  );
  final note = AdvancedTextFieldController<String>(jsonKey: 'note');
}

const cities = {
  'PL': ['Warszawa', 'Kraków'],
  'DE': ['Berlin'],
};

class AddressForm extends AdvancedFormController {
  AddressForm({required bool cityFirst}) {
    registerFields(
      cityFirst ? [street, city, country] : [country, city, street],
    );
    // Another country clears the street and swaps the list of cities.
    addRelation(country, (value) => value, (code) {
      street.reset();
      city.setOptions(cities[code] ?? const []);
    });
  }

  final country = AdvancedSingleSelectFieldController<String, String>(
    jsonKey: 'country',
    initialValue: null,
    options: const ['PL', 'DE'],
  );
  final city = AdvancedSingleSelectFieldController<String, String>(
    jsonKey: 'city',
    initialValue: null,
    options: const [],
  );
  final street = AdvancedTextFieldController<String>(jsonKey: 'street');
}

class MemberForm extends AdvancedFormController {
  MemberForm() {
    registerFields([fullName]);
  }

  final fullName = AdvancedTextFieldController<String>(jsonKey: 'fullName');
}

/// The documented recipe for a list whose length is the user's: the owner
/// saves it as an array and builds the members back.
class TeamForm extends AdvancedFormController {
  final members = <MemberForm>[];

  MemberForm addMember() {
    final member = MemberForm();
    members.add(member);
    addSubform(member);
    return member;
  }

  void removeMember(MemberForm member) {
    members.remove(member);
    removeSubform(member);
  }

  @override
  Map<String, Object?> valuesToJson() => {
        ...super.valuesToJson(),
        'members': [for (final member in members) member.valuesToJson()],
      };

  @override
  void restoreValues(Object? json) {
    super.restoreValues(json);
    if (json case {'members': final List<Object?> saved}) {
      while (members.length < saved.length) {
        addMember();
      }
      while (members.length > saved.length) {
        removeMember(members.last);
      }
      for (final (index, member) in members.indexed) {
        member.restoreValues(saved[index]);
      }
    }
  }
}

class WizardForm extends AdvancedFormController {
  WizardForm() {
    registerFields([needsInvoice]);
    addSubform(team, jsonKey: 'team');
    addSubform(
      invoice,
      jsonKey: 'invoice',
      enabled: () => needsInvoice.fieldValue,
    );
  }

  final needsInvoice = AdvancedBooleanFieldController<String>(
    jsonKey: 'needsInvoice',
  );
  final team = TeamForm();
  final invoice = MemberForm();
}

/// A list owner written as many apps would: it casts, trusting the draft to
/// be of this version, so a draft from before the list existed makes it
/// throw.
class CastingTeamForm extends AdvancedFormController {
  CastingTeamForm() {
    registerFields([lead]);
  }

  final lead = AdvancedTextFieldController<String>(jsonKey: 'lead');
  final names = <String>[];

  @override
  void restoreValues(Object? json) {
    super.restoreValues(json);
    names
      ..clear()
      ..addAll(((json! as Map)['members'] as List).cast<String>());
  }
}

class UriField extends AdvancedFieldController<Uri?, String> {
  UriField({super.jsonKey}) : super(initialValue: null);

  @override
  Object? valueToJson() => fieldValue?.toString();

  @override
  void restoreValue(Object? json) =>
      prefill(json == null ? null : Uri.parse(json as String));
}

class PersonSection extends AdvancedFormController {
  PersonSection() {
    registerFields([name]);
  }

  final name = AdvancedTextFieldController<String>(jsonKey: 'name');
}

class CompanySection extends AdvancedFormController {
  CompanySection() {
    registerFields([taxId]);
  }

  final taxId = AdvancedTextFieldController<String>(jsonKey: 'taxId');
}

/// The docs' pattern for swapping one section for another, with the keys
/// given once, when the sections are first added.
class CustomerForm extends AdvancedFormController {
  CustomerForm() {
    registerFields([type]);
    addSubform(person, jsonKey: 'person');
    addSubform(company, jsonKey: 'company');
    removeSubform(company);
    addRelation(type, (type) => type, (type) {
      if (type == 'company') {
        removeSubform(person);
        addSubform(company);
      } else {
        removeSubform(company);
        addSubform(person);
      }
    });
  }

  final type = AdvancedTextFieldController<String>(
    jsonKey: 'type',
    initialValue: 'person',
  );
  final person = PersonSection();
  final company = CompanySection();
}

void main() {
  group('options that arrive after the draft', () {
    test('the saved choice waits for them and is selected then', () {
      final form = CompanyForm()
        ..restoreValues({
          'country': 'PL',
          'markets': ['DE', 'PL'],
        });
      expect(form.country.fieldValue, isNull);

      form.country.setOptions(const [poland, germany]);
      form.markets.setOptions(const [poland, germany]);

      expect(form.country.fieldValue, poland);
      expect(form.markets.fieldValue, {poland, germany});
      expect(form.value.validationErrors, isEmpty);
    });

    test('a save made while they load does not erase the choice', () async {
      final form = CompanyForm()
        ..restoreValues({
          'country': 'PL',
          'markets': ['DE'],
        });
      var disk = <String, Object?>{};
      form.autosave((json) => disk = json);

      form.note.setValue('typed while the countries load');
      await Future<void>.delayed(Duration.zero);

      expect(disk['country'], 'PL');
      expect(disk['markets'], ['DE']);
    });

    test('a choice that is not on the list when it arrives is dropped', () {
      final form = CompanyForm()
        ..restoreValues({'country': 'XX'})
        ..country.setOptions(const [poland, germany]);
      expect(form.country.fieldValue, isNull);
      expect(form.valuesToJson()['country'], isNull);
    });

    test('a reset forgets the waiting choice', () {
      final form = CompanyForm()
        ..restoreValues({'country': 'PL'})
        ..resetAll()
        ..country.setOptions(const [poland, germany]);
      expect(form.country.fieldValue, isNull);
    });

    test('a choice that is not on the list is written out of the draft',
        () async {
      final form = CompanyForm()
        ..restoreValues({
          'country': 'XX',
          'markets': ['XX'],
        });
      Map<String, Object?>? disk;
      form.autosave((json) => disk = json);

      form.country.setOptions(const [poland, germany]);
      await Future<void>.delayed(Duration.zero);
      expect(disk, {
        'country': null,
        'markets': ['XX'],
        'note': '',
      });

      form.markets.setOptions(const [poland, germany]);
      await Future<void>.delayed(Duration.zero);
      expect(disk!['markets'], isEmpty);
    });

    test('a choice that is on the list is written as it was', () async {
      final form = CompanyForm()..restoreValues({'country': 'PL'});
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add);

      form.country.setOptions(const [poland, germany]);
      await Future<void>.delayed(Duration.zero);

      expect(form.country.fieldValue, poland);
      // The draft already says PL.
      expect(writes, isEmpty);
    });

    test('a waiting choice that a reset forgets is written out', () async {
      final form = CompanyForm()..restoreValues({'country': 'PL'});
      Map<String, Object?>? disk;
      form.autosave((json) => disk = json);

      form.country.reset();
      await Future<void>.delayed(Duration.zero);

      expect(disk!['country'], isNull);
    });

    test('a draft read while the options load reaches a running autosave',
        () async {
      final form = CompanyForm();
      Map<String, Object?>? disk;
      form
        ..autosave((json) => disk = json)
        ..restoreValues({'country': 'PL'});
      await Future<void>.delayed(Duration.zero);

      expect(disk!['country'], 'PL');
    });
  });

  group('a multi-select', () {
    test('lists its options in the order of options, as they were picked', () {
      final pickedLast = MarketsForm()
        ..markets.addValue(germany)
        ..markets.addValue(poland);
      final pickedFirst = MarketsForm()
        ..markets.addValue(poland)
        ..markets.addValue(germany);
      expect(pickedLast.valuesToJson(), {
        'markets': ['PL', 'DE'],
      });
      expect(pickedFirst.valuesToJson(), pickedLast.valuesToJson());
    });

    test('lists a value that is not in options last', () {
      final form = MarketsForm()..markets.setValue({france, poland});
      expect(form.valuesToJson(), {
        'markets': ['PL', 'FR'],
      });
    });

    test('comes back as it was saved, picked in any order', () {
      final filled = MarketsForm()
        ..markets.addValue(germany)
        ..markets.addValue(poland);
      final saved = jsonEncode(filled.valuesToJson());
      final form = MarketsForm()..restoreValues(jsonDecode(saved));
      expect(form.valuesToJson(), jsonDecode(saved));
    });

    test(
        'comes back as it was saved over the same options held in another '
        'order', () {
      // Picked again, so the field holds them in another order than the
      // initial value, which a restore cannot change: as a set, the value is
      // the same.
      final filled = MarketsForm(initialValue: {poland, germany})
        ..markets.removeValue(poland)
        ..markets.addValue(poland);
      final saved = jsonEncode(filled.valuesToJson());
      final form = MarketsForm(initialValue: {poland, germany})
        ..restoreValues(jsonDecode(saved));
      expect(form.valuesToJson(), jsonDecode(saved));
    });
  });

  for (final cityFirst in [false, true]) {
    test(
        'relations between fields do not undo a restore '
        '(cityFirst: $cityFirst)', () {
      final form = AddressForm(cityFirst: cityFirst)
        ..restoreValues(
            {'country': 'PL', 'city': 'Kraków', 'street': 'Wróbla 8A'});
      expect(form.country.fieldValue, 'PL');
      expect(form.city.fieldValue, 'Kraków');
      expect(form.street.fieldValue, 'Wróbla 8A');
    });
  }

  group('a section swapped by hand', () {
    test('is not saved while it is out, and comes back under its key', () {
      final form = CustomerForm();
      form.person.name.setValue('Jan');

      form.type.setValue('company');
      form.company.taxId.setValue('123');
      expect(form.valuesToJson(), {
        'type': 'company',
        'company': {'taxId': '123'},
      });

      form.type.setValue('person');
      expect(form.valuesToJson(), {
        'type': 'person',
        'person': {'name': 'Jan'},
      });
    });

    test('comes back from a draft, the swap included', () {
      final filled = CustomerForm()..type.setValue('company');
      filled.company.taxId.setValue('123');
      final saved = jsonEncode(filled.valuesToJson());

      final form = CustomerForm()..restoreValues(jsonDecode(saved));
      expect(form.value.subforms, {form.company});
      expect(form.company.taxId.fieldValue, '123');
      expect(form.valuesToJson(), jsonDecode(saved));
    });

    test('takes another key given on the way back', () {
      final section = PersonSection();
      final form = AdvancedFormController()
        ..addSubform(section, jsonKey: 'a')
        ..removeSubform(section)
        ..addSubform(section, jsonKey: 'b');
      expect(form.valuesToJson().keys, ['b']);
    });

    test('may share its key with the section it is swapped for', () {
      final person = PersonSection();
      final company = CompanySection();
      final form = AdvancedFormController()
        ..addSubform(person, jsonKey: 'customer')
        ..removeSubform(person)
        ..addSubform(company, jsonKey: 'customer');
      company.taxId.setValue('123');
      expect(form.valuesToJson(), {
        'customer': {'taxId': '123'},
      });

      form
        ..removeSubform(company)
        ..addSubform(person);
      expect(form.valuesToJson(), {
        'customer': {'name': ''},
      });
    });
  });

  group('a list of subforms, saved by its owner', () {
    WizardForm filled() {
      final form = WizardForm();
      form.team.addMember().fullName.setValue('Ola');
      form.team.addMember().fullName.setValue('Jan');
      return form;
    }

    test('comes back with every member', () {
      final saved = jsonEncode(filled().valuesToJson());
      final form = WizardForm()..restoreValues(jsonDecode(saved));
      expect(
        [for (final member in form.team.members) member.fullName.fieldValue],
        ['Ola', 'Jan'],
      );
      expect(form.valuesToJson(), jsonDecode(saved));
    });

    test('removing a member reaches the autosave of the root', () async {
      final form = filled();
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add);

      form.team.removeMember(form.team.members.first);
      await Future<void>.delayed(Duration.zero);

      expect(writes.last['team'], {
        'members': [
          {'fullName': 'Jan'},
        ],
      });
    });

    test('a shorter draft over a longer list removes the extra members', () {
      final form = filled()
        ..restoreValues({
          'team': {
            'members': [
              {'fullName': 'Only'},
            ],
          },
        });
      expect(form.team.members.single.fullName.fieldValue, 'Only');
      expect(form.team.value.subforms, hasLength(1));
    });
  });

  group('autosave', () {
    test('a field without a jsonKey writes nothing', () async {
      final saved = AdvancedTextFieldController<String>(jsonKey: 'name');
      final secret = AdvancedTextFieldController<String>();
      final form = AdvancedFormController()..registerFields([saved, secret]);
      addTearDown(form.dispose);
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add);

      secret.setValue('1234');
      await Future<void>.delayed(Duration.zero);
      expect(writes, isEmpty);

      saved.setValue('Ada');
      secret.setValue('12345');
      await Future<void>.delayed(Duration.zero);
      expect(writes, [
        {'name': 'Ada'},
      ]);

      secret.setValue('');
      await Future<void>.delayed(Duration.zero);
      expect(writes, hasLength(1));
    });

    test('a value typed back is written, as the draft holds the other one',
        () async {
      final field = AdvancedTextFieldController<String>(jsonKey: 'name');
      final form = AdvancedFormController()..registerFields([field]);
      addTearDown(form.dispose);
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add);

      field.setValue('a');
      await Future<void>.delayed(Duration.zero);
      field.setValue('');
      await Future<void>.delayed(Duration.zero);

      expect(writes, [
        {'name': 'a'},
        {'name': ''},
      ]);
    });

    testWidgets('a value typed and taken back within the wait writes nothing',
        (tester) async {
      final field = AdvancedTextFieldController<String>(jsonKey: 'name');
      final form = AdvancedFormController()..registerFields([field]);
      final writes = <Map<String, Object?>>[];
      form.autosave(writes.add, debounce: const Duration(milliseconds: 300));

      field.setValue('a');
      await tester.pump(const Duration(milliseconds: 100));
      field.setValue('');
      await tester.pump(const Duration(milliseconds: 300));
      expect(writes, isEmpty);

      form.dispose();
      expect(writes, isEmpty);
    });

    test('a change of nothing saved does not queue behind a write in progress',
        () async {
      final saved = AdvancedTextFieldController<String>(jsonKey: 'name');
      final secret = AdvancedTextFieldController<String>();
      final form = AdvancedFormController()..registerFields([saved, secret]);
      addTearDown(form.dispose);
      final writes = <Map<String, Object?>>[];
      final gate = Completer<void>();
      final stop = form.autosave((json) {
        writes.add(json);
        return gate.future;
      });

      saved.setValue('Ada');
      await Future<void>.delayed(Duration.zero);
      secret.setValue('1234');
      await Future<void>.delayed(Duration.zero);
      gate.complete();
      await stop();

      expect(writes, hasLength(1));
    });

    test('after a write that failed, the same values are written again',
        () async {
      final reported = <Object>[];
      final previous = FlutterError.onError;
      FlutterError.onError = (details) => reported.add(details.exception);
      addTearDown(() => FlutterError.onError = previous);

      final saved = AdvancedTextFieldController<String>(jsonKey: 'name');
      final secret = AdvancedTextFieldController<String>();
      final form = AdvancedFormController()..registerFields([saved, secret]);
      addTearDown(form.dispose);
      final writes = <Map<String, Object?>>[];
      var diskIsFull = true;
      form.autosave((json) {
        if (diskIsFull) {
          return Future<void>.error(StateError('disk full'));
        }
        writes.add(json);
        return Future<void>.value();
      });

      saved.setValue('Ada');
      await Future<void>.delayed(Duration.zero);
      expect(reported.single, isStateError);

      diskIsFull = false;
      secret.setValue('1234');
      await Future<void>.delayed(Duration.zero);
      expect(writes, [
        {'name': 'Ada'},
      ]);
    });

    test('says at once that a name is used twice', () {
      final form = AdvancedFormController()
        ..registerFields([
          AdvancedTextFieldController<String>(jsonKey: 'a'),
          AdvancedTextFieldController<String>(jsonKey: 'a'),
        ]);
      expect(() => form.autosave((_) {}), throwsStateError);
    });

    test('a save that throws is reported and the form still disposes', () {
      final reported = <Object>[];
      final previous = FlutterError.onError;
      FlutterError.onError = (details) => reported.add(details.exception);
      addTearDown(() => FlutterError.onError = previous);

      final field = AdvancedTextFieldController<String>(jsonKey: 'a');
      final form = AdvancedFormController()
        ..registerFields([field])
        ..autosave(
          (_) => throw StateError('disk full'),
          debounce: const Duration(seconds: 1),
        );
      field.setValue('x');
      form.dispose();

      expect(reported.single, isStateError);
      expect(field.isDisposed, isTrue);
    });
  });

  group('values', () {
    test('a whole number is taken by a double field', () {
      final rate = AdvancedFieldController<double?, String>(
        jsonKey: 'rate',
        initialValue: null,
      );
      AdvancedFormController()
        ..registerFields([rate])
        ..restoreValues(jsonDecode('{"rate": 3}'));
      expect(rate.fieldValue, 3.0);
    });

    test('a field class of your own that throws does not stop the others', () {
      final uri = UriField(jsonKey: 'uri');
      final other = AdvancedTextFieldController<String>(jsonKey: 'other');
      final reported = <FlutterErrorDetails>[];
      final previous = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);

      AdvancedFormController()
        ..registerFields([uri, other])
        ..restoreValues({'uri': 42, 'other': 'kept'});

      expect(uri.fieldValue, isNull);
      expect(other.fieldValue, 'kept');
      expect(reported.single.context.toString(), contains('"uri"'));
    });

    test('a subform of your own that throws does not stop the others', () {
      final title = AdvancedTextFieldController<String>(jsonKey: 'title');
      final team = CastingTeamForm();
      final contact = MemberForm();
      final reported = <FlutterErrorDetails>[];
      final previous = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);

      // A draft from before the team had members.
      AdvancedFormController()
        ..registerFields([title])
        ..addSubform(team, jsonKey: 'team')
        ..addSubform(contact, jsonKey: 'contact')
        ..restoreValues({
          'title': 'Launch',
          'team': {'lead': 'Ola'},
          'contact': {'fullName': 'Jan'},
        });

      expect(title.fieldValue, 'Launch');
      // Put back before the override threw.
      expect(team.lead.fieldValue, 'Ola');
      expect(contact.fullName.fieldValue, 'Jan');
      // Once, though the values changed and the draft was read again.
      expect(reported.single.context.toString(), contains('"team"'));
    });

    test('read-only fields are left alone', () {
      final field = AdvancedTextFieldController<String>(jsonKey: 'a');
      final form = AdvancedFormController()
        ..registerFields([field])
        ..markReadOnly()
        ..restoreValues({'a': 'x'});
      expect(field.fieldValue, '');
      form.dispose();
    });
  });
}
