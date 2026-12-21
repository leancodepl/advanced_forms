import 'dart:convert';

import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

final dateCodec = FieldCodec<DateTime?>(
  encode: (date) => date?.toIso8601String(),
  decode: (json) => json == null ? null : DateTime.parse(json as String),
);

void main() {
  group('FieldCodec', () {
    test('encodes with one function and decodes with the other', () {
      final date = DateTime.utc(1990, 4, 12);

      expect(dateCodec.encode(date), '1990-04-12T00:00:00.000Z');
      expect(dateCodec.decode('1990-04-12T00:00:00.000Z'), date);
      expect(dateCodec.encode(null), isNull);
      expect(dateCodec.decode(null), isNull);
    });

    test('saves and restores a field that holds a value JSON does not', () {
      AdvancedFieldController<DateTime?, String> birthDate() =>
          AdvancedFieldController<DateTime?, String>(
            jsonKey: 'birthDate',
            initialValue: null,
            jsonCodec: dateCodec,
          );
      final first = birthDate()..setValue(DateTime.utc(1990, 4, 12));
      final saved = jsonEncode(
        (AdvancedFormController()..registerFields([first])).valuesToJson(),
      );

      final second = birthDate();
      AdvancedFormController()
        ..registerFields([second])
        ..restoreValues(jsonDecode(saved));

      expect(saved, '{"birthDate":"1990-04-12T00:00:00.000Z"}');
      expect(second.fieldValue, DateTime.utc(1990, 4, 12));
    });
  });
}
