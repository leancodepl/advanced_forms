// A server that sends error codes: each field says which codes are its own
// with `serverError:`, and `form.assignServerErrors()` sets them.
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

/// A form with a dozen server codes. Each field says which server errors are
/// its own, next to its validator. The code that submits the form no longer
/// knows the fields.
class ProviderForm extends AdvancedFormController {
  ProviderForm() {
    registerFields([name, description, address, location, type, cover, thumb]);
  }

  final name = AdvancedTextFieldController<ProviderError>(
    validator: filled(ProviderError.nameIsNullOrEmpty),
    serverError: (e) => switch (e) {
      ValidationError(code: Codes.nameIsNullOrEmpty) =>
        ProviderError.nameIsNullOrEmpty,
      ValidationError(code: Codes.nameIsTooLong) => ProviderError.nameIsTooLong,
      _ => null,
    },
  );
  final description = AdvancedTextFieldController<ProviderError>(
    validator: filled(ProviderError.descriptionIsNullOrEmpty),
    serverError: (e) => switch (e) {
      ValidationError(code: Codes.descriptionIsNullOrEmpty) =>
        ProviderError.descriptionIsNullOrEmpty,
      ValidationError(code: Codes.descriptionIsTooLong) =>
        ProviderError.descriptionIsTooLong,
      _ => null,
    },
  );
  final address = AdvancedTextFieldController<ProviderError>(
    validator: filled(ProviderError.addressIsNullOrEmpty),
    serverError: (e) => switch (e) {
      ValidationError(code: Codes.addressIsNullOrEmpty) =>
        ProviderError.addressIsNullOrEmpty,
      ValidationError(code: Codes.addressIsTooLong) =>
        ProviderError.addressIsTooLong,
      _ => null,
    },
  );
  // One UI field, three server codes about two server properties.
  final location = AdvancedFieldController<(double, double)?, ProviderError>(
    initialValue: null,
    serverError: (e) => switch (e) {
      ValidationError(code: Codes.locationIsNull) =>
        ProviderError.locationIsNull,
      ValidationError(code: Codes.locationLatitudeIsOutOfRange) =>
        ProviderError.locationLatitudeIsOutOfRange,
      ValidationError(code: Codes.locationLongitudeIsOutOfRange) =>
        ProviderError.locationLongitudeIsOutOfRange,
      _ => null,
    },
  );
  final type = AdvancedSingleSelectFieldController<String, ProviderError>(
    initialValue: 'barber',
    options: const ['barber', 'spa'],
    serverError: (e) => switch (e) {
      ValidationError(code: Codes.typeIsNullOrInvalid) =>
        ProviderError.typeIsNullOrInvalid,
      _ => null,
    },
  );
  final cover = AdvancedFieldController<Uri?, ProviderError>(
    initialValue: null,
    serverError: (e) => switch (e) {
      ValidationError(code: Codes.coverPhotoIsInvalid) =>
        ProviderError.coverPhotoIsInvalid,
      _ => null,
    },
  );
  final thumb = AdvancedFieldController<Uri?, ProviderError>(
    initialValue: null,
    serverError: (e) => switch (e) {
      ValidationError(code: Codes.thumbnailIsInvalid) =>
        ProviderError.thumbnailIsInvalid,
      _ => null,
    },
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

  test('a field claims every error it answers to and shows the first', () {
    final form = ProviderForm();
    final unclaimed = form.assignServerErrors(const [
      ValidationError(Codes.nameIsNullOrEmpty, 'Empty', 'Name'),
      ValidationError(Codes.nameIsTooLong, 'Too long', 'Name'),
    ]);
    expect(form.name.error, ProviderError.nameIsNullOrEmpty);
    expect(unclaimed, isEmpty);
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
      serverError: (e) => e == 'good' ? 'taken' : null,
    );
    final bad = AdvancedTextFieldController<String>(
      serverError: (e) => (e as String) == 'x' ? 'never' : null,
    );
    final form = AdvancedFormController()..registerFields([good, bad]);
    expect(
      () => form.assignServerErrors(<Object>['good', 42]),
      throwsA(anything),
    );
    expect(good.error, isNull);
  });

  test('a disposed form takes nothing', () {
    final form = ProviderForm()..dispose();
    const error = ValidationError(Codes.nameIsTooLong, 'Too long', 'Name');
    expect(form.assignServerErrors(const [error]), [error]);
  });
}
