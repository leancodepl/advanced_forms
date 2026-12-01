// A server response mapped onto fields: each field says which errors are its
// own with `serverError:`, and `form.assignServerErrors()` hands them out.
import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

// ---------- 1. A flat list of {code, message, propertyName}.
class ValidationError {
  const ValidationError(this.code, this.message, this.propertyName);
  final int code;
  final String message;
  final String propertyName;
}

abstract final class Codes {
  static const nameIsNullOrEmpty = 1;
  static const nameIsTooLong = 2;
  static const typeIsNullOrInvalid = 3;
  static const descriptionIsNullOrEmpty = 4;
  static const descriptionIsTooLong = 5;
  static const coverPhotoIsInvalid = 6;
  static const thumbnailIsInvalid = 7;
  static const addressIsNullOrEmpty = 8;
  static const addressIsTooLong = 9;
  static const locationIsNull = 10;
  static const locationLatitudeIsOutOfRange = 11;
  static const locationLongitudeIsOutOfRange = 12;
  static const providerLimitReached = 13; // belongs to no field
}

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

// ---------- 2. REST 422 / problem details: a map keyed by field path, the
// value is a message for the user. The field's error type is String.
typedef FieldMessage = MapEntry<String, String>;

class AddressForm extends AdvancedFormController {
  AddressForm() {
    registerFields([street, city]);
  }

  final street = AdvancedTextFieldController<String>(
    serverError: (e) => switch (e) {
      FieldMessage(key: 'address.street', :final value) => value,
      _ => null,
    },
  );
  final city = AdvancedTextFieldController<String>(
    serverError: (e) => switch (e) {
      FieldMessage(key: 'address.city', :final value) => value,
      _ => null,
    },
  );
}

class CheckoutForm extends AdvancedFormController {
  CheckoutForm() {
    registerFields([email, start, end]);
    addSubform(address);
  }

  final email = AdvancedTextFieldController<String>(
    serverError: (e) => switch (e) {
      FieldMessage(key: 'email', :final value) => value,
      _ => null,
    },
  );
  // A cross-field rule: the server reports it once, both fields show it.
  final start = AdvancedTextFieldController<String>(
    serverError: (e) => switch (e) {
      FieldMessage(key: 'dateRange', :final value) => value,
      _ => null,
    },
  );
  final end = AdvancedTextFieldController<String>(
    serverError: (e) => switch (e) {
      FieldMessage(key: 'dateRange', :final value) => value,
      _ => null,
    },
  );
  final address = AddressForm();
}

void main() {
  test('CQRS codes land on their fields; the rest comes back', () {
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

  test('a field shows the first of its errors; the others come back', () {
    final form = ProviderForm();
    const tooLong = ValidationError(Codes.nameIsTooLong, 'Too long', 'Name');
    final rest = form.assignServerErrors(const [
      ValidationError(Codes.nameIsNullOrEmpty, 'Empty', 'Name'),
      tooLong,
    ]);
    expect(form.name.error, ProviderError.nameIsNullOrEmpty);
    // Not lost: nothing shows it, so the caller gets it.
    expect(rest, [tooLong]);
  });

  test('nothing is cleared: a field that takes nothing keeps its state', () {
    final form = ProviderForm();
    final first = form.assignServerErrors(const [
      ValidationError(Codes.nameIsTooLong, 'Too long', 'Name'),
    ]);
    final second = form.assignServerErrors(const <ValidationError>[]);
    expect([...first, ...second], isEmpty);
    expect(form.name.error, ProviderError.nameIsTooLong);
  });

  test('a subtree with validation switched off is not asked', () {
    final form = CheckoutForm();
    form.address.setValidationEnabled(false);
    final rest = form.assignServerErrors(
      {'address.street': 'Unknown street'}.entries,
    );
    expect(form.address.street.error, isNull);
    expect(rest, hasLength(1));
    expect(form.value.canSubmit, isTrue);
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
        () => form.assignServerErrors(<Object>['good', 42]), throwsA(anything));
    expect(good.error, isNull);
  });

  test('a disposed form takes nothing', () {
    final form = ProviderForm()..dispose();
    const error = ValidationError(Codes.nameIsTooLong, 'Too long', 'Name');
    expect(form.assignServerErrors(const [error]), [error]);
  });

  test('two forms that share a response: chain them', () {
    final profile = CheckoutForm();
    final address = AddressForm();
    final rest = address.assignServerErrors(
      profile.assignServerErrors(
        {'email': 'Taken', 'address.city': 'Unknown', 'captcha': 'x'}.entries,
      ),
    );
    expect(profile.email.error, 'Taken');
    // Both trees have a field for it; the first form asked takes it.
    expect(profile.address.city.error, 'Unknown');
    expect(address.city.error, isNull);
    expect(rest.map((e) => e.key), ['captcha']);
  });

  test('a path-keyed 422 reaches subform fields and cross-field pairs', () {
    final form = CheckoutForm();
    final unclaimed = form.assignServerErrors(
      {
        'email': 'Already registered',
        'address.street': 'Unknown street',
        'dateRange': 'End is before start',
        'captcha': 'Try again',
      }.entries,
    );

    expect(form.email.error, 'Already registered');
    expect(form.address.street.error, 'Unknown street');
    expect(form.address.city.error, isNull);
    expect(form.start.error, 'End is before start');
    expect(form.end.error, 'End is before start');
    expect(unclaimed.map((e) => e.key), ['captcha']);
  });

  test('a detached section is not offered anything', () {
    final form = CheckoutForm();
    form.removeSubform(form.address);
    final unclaimed = form.assignServerErrors(
      {'address.street': 'Unknown street'}.entries,
    );
    expect(form.address.street.error, isNull);
    expect(unclaimed, hasLength(1));
  });
}
