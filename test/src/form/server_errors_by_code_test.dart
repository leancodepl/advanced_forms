// A server that sends error codes: each field says which codes are its own
// with `mapServerErrors:`, and `form.assignServerErrors()` sets them.
import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_errors_fixtures.dart';

enum ProviderError {
  nameIsNullOrEmpty,
  nameIsTooLong,
  typeIsNullOrInvalid,
  descriptionIsNullOrEmpty,
  descriptionIsTooLong,
  coverPhotoIsInvalid,
  thumbnailIsInvalid,
  addressIsNullOrEmpty,
  addressIsTooLong,
  locationIsNull,
  locationLatitudeIsOutOfRange,
  locationLongitudeIsOutOfRange,
}

/// Returns a `mapServerErrors` callback that answers with the error from
/// [mine] for the first server error whose code is a key of [mine].
ProviderError? Function(List<Object>) byCode(Map<int, ProviderError> mine) =>
    (errors) => errors
        .whereType<ValidationError>()
        .map((error) => mine[error.code])
        .nonNulls
        .firstOrNull;

/// A form with a dozen server codes. Each field says which server errors are
/// its own, next to its validator. The code that submits the form no longer
/// knows the fields.
class ProviderForm extends AdvancedFormController {
  ProviderForm() {
    registerFields([name, description, address, location, type, cover, thumb]);
  }

  final name = AdvancedTextFieldController<ProviderError>(
    validator: filled(ProviderError.nameIsNullOrEmpty),
    // Written in place, without the helper.
    mapServerErrors: (errors) => errors
        .map(
          (error) => switch (error) {
            ValidationError(code: Codes.nameIsNullOrEmpty) =>
              ProviderError.nameIsNullOrEmpty,
            ValidationError(code: Codes.nameIsTooLong) =>
              ProviderError.nameIsTooLong,
            _ => null,
          },
        )
        .nonNulls
        .firstOrNull,
  );
  final description = AdvancedTextFieldController<ProviderError>(
    validator: filled(ProviderError.descriptionIsNullOrEmpty),
    mapServerErrors: byCode({
      Codes.descriptionIsNullOrEmpty: ProviderError.descriptionIsNullOrEmpty,
      Codes.descriptionIsTooLong: ProviderError.descriptionIsTooLong,
    }),
  );
  final address = AdvancedTextFieldController<ProviderError>(
    validator: filled(ProviderError.addressIsNullOrEmpty),
    mapServerErrors: byCode({
      Codes.addressIsNullOrEmpty: ProviderError.addressIsNullOrEmpty,
      Codes.addressIsTooLong: ProviderError.addressIsTooLong,
    }),
  );
  // One UI field, three server codes about two server properties.
  final location = AdvancedFieldController<(double, double)?, ProviderError>(
    initialValue: null,
    mapServerErrors: byCode({
      Codes.locationIsNull: ProviderError.locationIsNull,
      Codes.locationLatitudeIsOutOfRange:
          ProviderError.locationLatitudeIsOutOfRange,
      Codes.locationLongitudeIsOutOfRange:
          ProviderError.locationLongitudeIsOutOfRange,
    }),
  );
  final type = AdvancedSingleSelectFieldController<String, ProviderError>(
    initialValue: 'barber',
    options: const ['barber', 'spa'],
    mapServerErrors: byCode({
      Codes.typeIsNullOrInvalid: ProviderError.typeIsNullOrInvalid,
    }),
  );
  final cover = AdvancedFieldController<Uri?, ProviderError>(
    initialValue: null,
    mapServerErrors: byCode({
      Codes.coverPhotoIsInvalid: ProviderError.coverPhotoIsInvalid,
    }),
  );
  final thumb = AdvancedFieldController<Uri?, ProviderError>(
    initialValue: null,
    mapServerErrors: byCode({
      Codes.thumbnailIsInvalid: ProviderError.thumbnailIsInvalid,
    }),
  );
}

void main() {
  test('codes land on their fields and an unknown one is returned', () {
    final form = ProviderForm();
    final response = [
      const ValidationError(Codes.nameIsTooLong, 'Name too long', 'Name'),
      const ValidationError(
        Codes.locationLatitudeIsOutOfRange,
        'Latitude out of range',
        'Location.Latitude',
      ),
      const ValidationError(Codes.providerLimitReached, 'Limit reached', ''),
    ];

    final unclaimed = form.assignServerErrors(response);

    expect(form.name.error, ProviderError.nameIsTooLong);
    expect(form.location.error, ProviderError.locationLatitudeIsOutOfRange);
    expect(form.description.error, isNull);
    expect(unclaimed, [response[2]]);
    expect(form.value.canSubmit, isFalse);
  });

  test('the next edit of a field clears its server error', () {
    final form = ProviderForm();
    final rest = form.assignServerErrors([
      const ValidationError(Codes.nameIsTooLong, 'Name too long', 'Name'),
    ]);
    expect(rest, isEmpty);
    form.name.setValue('Shorter');
    expect(form.name.error, isNull);
  });

  test('a field claims every error it answers to', () {
    final form = ProviderForm();
    final unclaimed = form.assignServerErrors(const [
      ValidationError(Codes.nameIsNullOrEmpty, 'Empty', 'Name'),
      ValidationError(Codes.nameIsTooLong, 'Too long', 'Name'),
    ]);
    expect(form.name.error, ProviderError.nameIsNullOrEmpty);
    expect(unclaimed, isEmpty);
  });

  test('a field is asked about each error alone, then about its own together',
      () {
    final asked = <List<Object>>[];
    final name = AdvancedTextFieldController<String>(
      mapServerErrors: (errors) {
        asked.add(errors);
        final mine = errors.whereType<String>().toList();
        return mine.isEmpty ? null : mine.join(' and ');
      },
    );
    final form = AdvancedFormController()..registerFields([name]);

    final unclaimed = form.assignServerErrors(<Object>['empty', 42, 'long']);

    expect(asked, [
      ['empty'],
      [42],
      ['long'],
      ['empty', 'long'],
    ]);
    expect(name.error, 'empty and long');
    expect(unclaimed, [42]);
  });

  test('nothing is cleared: a field that claims nothing keeps its state', () {
    final form = ProviderForm();
    final first = form.assignServerErrors(const [
      ValidationError(Codes.nameIsTooLong, 'Too long', 'Name'),
    ]);
    final second = form.assignServerErrors(const <ValidationError>[]);
    expect([...first, ...second], isEmpty);
    expect(form.name.error, ProviderError.nameIsTooLong);
  });

  test('a callback that throws leaves the form as it was', () {
    final good = AdvancedTextFieldController<String>(
      mapServerErrors: (errors) => errors.contains('good') ? 'taken' : null,
    );
    final bad = AdvancedTextFieldController<String>(
      mapServerErrors: (errors) =>
          (errors.first as String) == 'x' ? 'never' : null,
    );
    final form = AdvancedFormController()..registerFields([good, bad]);
    expect(
      () => form.assignServerErrors(<Object>['good', 42]),
      throwsA(anything),
    );
    expect(good.error, isNull);
  });

  test('so does one that throws when asked about its errors together', () {
    final good = AdvancedTextFieldController<String>(
      mapServerErrors: (errors) => errors.contains('good') ? 'taken' : null,
    );
    final bad = AdvancedTextFieldController<String>(
      mapServerErrors: (errors) =>
          errors.length > 1 ? throw StateError('two') : 'one',
    );
    final form = AdvancedFormController()..registerFields([good, bad]);
    expect(
      () => form.assignServerErrors(<Object>['good', 'other']),
      throwsStateError,
    );
    expect(good.error, isNull);
    expect(bad.error, isNull);
  });

  test('a disposed form takes nothing', () {
    final form = ProviderForm()..dispose();
    const error = ValidationError(Codes.nameIsTooLong, 'Too long', 'Name');
    expect(form.assignServerErrors(const [error]), [error]);
  });
}
