// The corners of saving and restoring a draft: types JSON does not give back,
// read-only fields, forms that react to restored values.
import 'dart:convert';

import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class Money {
  const Money(this.cents); // no ==, like many DTOs
  final int cents;
}

class Office {
  const Office(this.id); // an option from an API: a class, not JSON
  final String id;
}

AdvancedSingleSelectFieldController<String, String> country({
  String? initialValue,
}) =>
    AdvancedSingleSelectFieldController<String, String>(
      jsonKey: 'country',
      initialValue: initialValue,
      options: const [],
    );

class AddressForm extends AdvancedFormController {
  AddressForm() {
    registerFields([city, country]);
    addRelation(country, (value) => value, (_) => city.prefill(''));
  }

  final city = AdvancedTextFieldController<String>(jsonKey: 'city');
  final country = AdvancedTextFieldController<String>(jsonKey: 'country');
}

class ChainForm extends AdvancedFormController {
  ChainForm() {
    registerFields([a, b, c]);
    addRelation(c, (value) => value, (_) => b.prefill(''));
    addRelation(b, (value) => value, (_) => a.prefill(''));
  }

  final a = AdvancedTextFieldController<String>(jsonKey: 'a');
  final b = AdvancedTextFieldController<String>(jsonKey: 'b');
  final c = AdvancedTextFieldController<String>(jsonKey: 'c');
}

class Switched<F extends AdvancedFormController>
    extends AdvancedFormController {
  Switched(this.section) {
    registerFields([toggle]);
    addSubform(section, jsonKey: 'section', enabled: () => toggle.fieldValue);
  }

  final F section;
  final toggle = AdvancedBooleanFieldController<String>(jsonKey: 'toggle');
}

class Outer<F extends AdvancedFormController> extends AdvancedFormController {
  Outer(this.inner) {
    addSubform(inner, jsonKey: 'inner');
  }

  final F inner;
}

// A field that holds a map, which JSON gives back without a codec.
class Preferences extends AdvancedFormController {
  Preferences() {
    registerFields([name, settings]);
  }

  final name = AdvancedTextFieldController<String>(jsonKey: 'name');
  final settings = AdvancedFieldController<Map<String, dynamic>, String>(
    jsonKey: 'settings',
    initialValue: const {},
  );
}

// The chain goes on above its section: a change of a clears d.
class ChainAbove extends AdvancedFormController {
  ChainAbove() {
    registerFields([d]);
    addSubform(chain, jsonKey: 'chain');
    addRelation(chain.a, (value) => value, (_) => d.prefill(''));
  }

  final d = AdvancedTextFieldController<String>(jsonKey: 'd');
  final chain = ChainForm();
}

void main() {
  test('values kept around setOptions survive a resetting relation', () {
    final form = LateCountryForm()
      ..restoreValues({'country': 'PL', 'city': 'Gdańsk'});
    final before = form.valuesToJson();
    form.country.setOptions(const ['PL', 'DE']);
    expect(form.city.fieldValue, '');
    form.restoreValues(before);
    expect(form.valuesToJson(), {'country': 'PL', 'city': 'Gdańsk'});
  });

  group('a field whose type JSON does not give back', () {
    test('is refused when it is saved, whatever it holds', () {
      final tags = AdvancedFieldController<List<String>, String>(
        jsonKey: 'tags',
        initialValue: const [],
      );
      final date = AdvancedFieldController<DateTime?, String>(
        jsonKey: 'date',
        initialValue: null,
      );
      expect(
        tags.valueToJson,
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(contains('"tags"'), contains('List<String>')),
          ),
        ),
      );
      // Caught when autosave starts, not when the first date is picked.
      final form = AdvancedFormController()..registerFields([date]);
      expect(() => form.autosave((_) {}), throwsStateError);
    });

    test('comes back with a codec', () {
      AdvancedFieldController<List<String>, String> tags() =>
          AdvancedFieldController<List<String>, String>(
            jsonKey: 'tags',
            initialValue: const [],
            jsonCodec: FieldCodec(
              encode: (tags) => tags,
              decode: (json) => List<String>.from(json! as List),
            ),
          );
      final first = tags()..setValue(['x', 'y']);
      final saved = jsonEncode(
        (AdvancedFormController()..registerFields([first])).valuesToJson(),
      );
      final second = tags();
      AdvancedFormController()
        ..registerFields([second])
        ..restoreValues(jsonDecode(saved));
      expect(second.fieldValue, ['x', 'y']);
    });

    test('a number that has no JSON is refused', () {
      final rate = AdvancedFieldController<double, String>(
        jsonKey: 'rate',
        initialValue: double.nan,
      );
      final form = AdvancedFormController()..registerFields([rate]);
      expect(form.valuesToJson, throwsStateError);
    });

    test('a select of a class without toJson is refused, picked or not', () {
      final office = AdvancedSingleSelectFieldController<Office, String>(
        jsonKey: 'office',
        initialValue: null,
        options: const [],
      );
      final offices = AdvancedMultiSelectFieldController<Office, String>(
        jsonKey: 'offices',
        initialValue: const {},
        options: const [],
      );
      for (final field in <AdvancedFieldController<Object?, String>>[
        office,
        offices,
      ]) {
        expect(
          field.valueToJson,
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('"${field.jsonKey}"'),
                contains('Office'),
                contains('toJson'),
              ),
            ),
          ),
        );
      }
      // Caught when autosave starts, not when the first office is picked.
      final form = AdvancedFormController()..registerFields([office]);
      expect(() => form.autosave((_) {}), throwsStateError);
    });

    test('a select of a class saves with a toJson, one of Object as it is', () {
      final office = AdvancedSingleSelectFieldController<Office, String>(
        jsonKey: 'office',
        initialValue: const Office('waw'),
        options: const [Office('waw')],
        toJson: (office) => office.id,
      );
      final tags = AdvancedMultiSelectFieldController<Object, String>(
        jsonKey: 'tags',
        initialValue: const {'new', 7},
        options: const ['new', 7],
      );
      final form = AdvancedFormController()..registerFields([office, tags]);
      expect(form.valuesToJson(), {
        'office': 'waw',
        'tags': ['new', 7],
      });
    });
  });

  group('a draft from another source than jsonDecode', () {
    // What a RestorationBucket keeps: the draft put through the codec it sends
    // to the engine, whose maps are Map<Object?, Object?>.
    Object? throughBucket(Map<String, Object?> json) {
      const codec = StandardMessageCodec();
      return codec.decodeMessage(codec.encodeMessage(json));
    }

    test('comes back whole, a field that holds a map included', () {
      final first = Outer(Preferences());
      first.inner.name.setValue('Ola');
      first.inner.settings.setValue({
        'theme': 'dark',
        'channels': {'email': true},
        'tags': [
          'new',
          {'id': 7},
        ],
      });
      final saved = first.valuesToJson();

      final second = Outer(Preferences())..restoreValues(throughBucket(saved));
      expect(second.valuesToJson(), saved);
      final settings = second.inner.settings.fieldValue;
      expect(settings['channels'], isA<Map<String, Object?>>());
      expect((settings['tags']! as List).last, isA<Map<String, Object?>>());
    });

    test('reaches a codec as jsonDecode would give it', () {
      AdvancedFieldController<Money, String> price() =>
          AdvancedFieldController<Money, String>(
            jsonKey: 'price',
            initialValue: const Money(0),
            jsonCodec: FieldCodec(
              encode: (money) => {'cents': money.cents},
              // Written for what jsonDecode gives, as a codec usually is.
              decode: (json) => Money(
                (json! as Map<String, dynamic>)['cents']! as int,
              ),
            ),
          );
      final first = price()..setValue(const Money(1250));
      final saved =
          (AdvancedFormController()..registerFields([first])).valuesToJson();

      final second = price();
      AdvancedFormController()
        ..registerFields([second])
        ..restoreValues(throughBucket(saved));
      expect(second.fieldValue.cents, 1250);
    });
  });

  group('a field that cannot encode its current value', () {
    late List<FlutterErrorDetails> reported;
    setUp(() {
      reported = [];
      final previous = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);
    });

    test('is restored all the same, and the encoding is what is reported', () {
      final date = AdvancedFieldController<DateTime?, String>(
        jsonKey: 'date',
        initialValue: null,
        jsonCodec: FieldCodec(
          // A mistake: the initial null cannot be encoded.
          encode: (date) => date!.toIso8601String(),
          decode: (json) => DateTime.parse(json! as String),
        ),
      );
      AdvancedFormController()
        ..registerFields([date])
        ..restoreValues({'date': '2020-01-01T00:00:00.000'});

      expect(date.fieldValue, DateTime(2020));
      expect(
        reported.single.context.toString(),
        'encoding the current value of field "date"',
      );
    });

    test('without a codec, is reported as the field, not the draft', () {
      final date = AdvancedFieldController<DateTime?, String>(
        jsonKey: 'date',
        initialValue: null,
      );
      AdvancedFormController()
        ..registerFields([date])
        ..restoreValues({'date': '2020-01-01T00:00:00.000'});

      expect(date.fieldValue, isNull);
      expect(reported.single.exception, isA<StateError>());
      expect(
        reported.single.context.toString(),
        'encoding the current value of field "date"',
      );
    });
  });

  group('an option that is no longer on the list', () {
    test('leaves a single select empty, not at its initial value', () {
      final delivery = AdvancedSingleSelectFieldController<String, String>(
        jsonKey: 'delivery',
        initialValue: 'courier',
        options: const ['courier'],
      );
      AdvancedFormController()
        ..registerFields([delivery])
        ..restoreValues({'delivery': 'locker'});
      expect(delivery.fieldValue, isNull);
    });

    test('leaves it empty also when the list arrives after the draft', () {
      final field = country(initialValue: 'DE')
        ..restoreValue('XX')
        ..setOptions(const ['PL', 'DE']);
      expect(field.fieldValue, isNull);
    });

    test('is dropped from a multi select, which keeps the rest', () {
      AdvancedMultiSelectFieldController<String, String> consents() =>
          AdvancedMultiSelectFieldController<String, String>(
            jsonKey: 'consents',
            initialValue: {'marketing'},
            options: const ['marketing', 'newsletter'],
          );
      expect(
        (consents()..restoreValue(['newsletter', 'sms'])).fieldValue,
        {'newsletter'},
      );
      expect((consents()..restoreValue(['sms'])).fieldValue, isEmpty);
    });
  });

  group('a choice that waits for its options', () {
    test('is selected even if the field was frozen meanwhile', () {
      final field = country()
        ..restoreValue('PL')
        ..markReadOnly()
        ..setOptions(const ['PL', 'DE'])
        ..unmarkReadOnly();
      expect(field.fieldValue, 'PL');
    });

    test('is what valueToJson returns, also over a value the field had', () {
      final field = country(initialValue: 'DE')..restoreValue('PL');
      expect(field.valueToJson(), 'PL');
      field
        ..setOptions(const [])
        ..setOptions(const ['PL', 'DE']);
      expect(field.fieldValue, 'PL');
    });

    test('survives a write the read-only field refused', () {
      final field = country()
        ..restoreValue('PL')
        ..markReadOnly()
        ..prefill('DE')
        ..unmarkReadOnly()
        ..setOptions(const ['PL', 'DE']);
      expect(field.fieldValue, 'PL');
    });

    test('is not taken by a field that is read-only when restored', () {
      final field = country()
        ..markReadOnly()
        ..restoreValue('PL')
        ..unmarkReadOnly()
        ..setOptions(const ['PL', 'DE']);
      expect(field.fieldValue, isNull);
    });

    test('multi select: frozen meanwhile, and refused writes', () {
      final field = AdvancedMultiSelectFieldController<String, String>(
        jsonKey: 'markets',
        initialValue: {},
        options: const [],
      )
        ..restoreValue(['PL'])
        ..markReadOnly()
        ..prefill({'DE'})
        ..setOptions(const ['PL', 'DE']);
      expect(field.fieldValue, {'PL'});
    });
  });

  group('restoreValues settles', () {
    test('inside a section that is switched off', () {
      final form = Switched(AddressForm())
        ..restoreValues({
          'toggle': false,
          'section': {'city': 'Waw', 'country': 'PL'},
        });
      expect(form.section.city.fieldValue, 'Waw');
    });

    test('through a chain of relations in a section the draft switches on', () {
      final form = Switched(ChainForm())
        ..restoreValues({
          'toggle': true,
          'section': {'a': '1', 'b': '2', 'c': '3'},
        });
      expect(form.section.valuesToJson(), {'a': '1', 'b': '2', 'c': '3'});
    });

    test('through a chain of relations two sections down', () {
      final form = Outer(Outer(ChainForm()))
        ..restoreValues({
          'inner': {
            'inner': {'a': '1', 'b': '2', 'c': '3'},
          },
        });
      expect(form.inner.inner.valuesToJson(), {'a': '1', 'b': '2', 'c': '3'});
    });

    test('through a chain that goes on in the form above the section', () {
      final draft = {
        'd': '4',
        'chain': {'a': '1', 'b': '2', 'c': '3'},
      };
      final form = ChainAbove()..restoreValues(draft);
      expect(form.valuesToJson(), draft);
    });

    test('in two sections that use the same keys', () {
      final form = AdvancedFormController();
      final billing = AddressForm();
      final shipping = AddressForm();
      form
        ..addSubform(billing, jsonKey: 'billing')
        ..addSubform(shipping, jsonKey: 'shipping')
        ..restoreValues({
          'billing': {'city': 'Waw', 'country': 'PL'},
          'shipping': {'city': 'Berlin', 'country': 'DE'},
        });
      expect(billing.valuesToJson(), {'city': 'Waw', 'country': 'PL'});
      expect(shipping.valuesToJson(), {'city': 'Berlin', 'country': 'DE'});
    });

    test('for another form restored from a listener of this one', () {
      final inner = AddressForm();
      final trigger = AdvancedTextFieldController<String>(jsonKey: 'trigger');
      final outer = AdvancedFormController()..registerFields([trigger]);
      outer.onValuesChanged.addListener(
        () => inner.restoreValues({'city': 'Waw', 'country': 'PL'}),
      );
      outer.restoreValues({'trigger': 'go'});
      expect(inner.city.fieldValue, 'Waw');
    });

    test('without reading a value twice, even one that has no ==', () {
      var reads = 0;
      final price = AdvancedFieldController<Money?, String>(
        jsonKey: 'price',
        initialValue: null,
        jsonCodec: FieldCodec(
          encode: (money) => money?.cents,
          decode: (json) {
            reads++;
            return json == null ? null : Money(json as int);
          },
        ),
      );
      var notified = 0;
      price.addListener(() => notified++);
      AdvancedFormController()
        ..registerFields([
          price,
          AdvancedTextFieldController<String>(jsonKey: 'a'),
        ])
        ..restoreValues({'price': 500, 'a': 'x'});
      expect(price.fieldValue?.cents, 500);
      expect(reads, 1);
      expect(notified, 1);
    });

    test('a map that is not typed as JSON is read too', () {
      final form = AddressForm()
        ..restoreValues(<Object?, Object?>{'city': 'Waw', 'country': 'PL'});
      expect(form.country.fieldValue, 'PL');
      expect(form.city.fieldValue, 'Waw');
    });

    test('a disposed form ignores it', () {
      final form = AddressForm()..dispose();
      expect(() => form.restoreValues({'city': 'Waw'}), returnsNormally);
    });
  });

  group('autosave', () {
    test('a save that stops its own autosave does not break dispose', () {
      final field = AdvancedTextFieldController<String>(jsonKey: 'a');
      final form = AdvancedFormController()..registerFields([field]);
      late VoidCallback stop;
      stop = form.autosave((_) => stop(), debounce: const Duration(seconds: 1));
      field.setValue('x');
      form.dispose();
      expect(form.isDisposed, isTrue);
      expect(field.isDisposed, isTrue);
    });

    test('writes nothing for a reset of a section that is switched off',
        () async {
      final form = Switched(AddressForm())..toggle.setValue(true);
      form.section.city.setValue('Waw');
      form.toggle.setValue(false);
      final writes = <Map<String, Object?>>[];
      form
        ..autosave(writes.add)
        ..resetAll();
      await Future<void>.delayed(Duration.zero);

      expect(writes, isEmpty);

      // The reset reached the section all the same.
      form.toggle.setValue(true);
      await Future<void>.delayed(Duration.zero);
      expect(writes.single, {
        'toggle': true,
        'section': {'city': '', 'country': ''},
      });
    });
  });
}

// The documented way through a relation that resets a field when the waiting
// choice is selected.
class LateCountryForm extends AdvancedFormController {
  LateCountryForm() {
    registerFields([country, city]);
    addRelation(country, (value) => value, (_) => city.reset());
  }

  final country = AdvancedSingleSelectFieldController<String, String>(
    jsonKey: 'country',
    initialValue: null,
    options: const [],
  );
  final city = AdvancedTextFieldController<String>(jsonKey: 'city');
}
