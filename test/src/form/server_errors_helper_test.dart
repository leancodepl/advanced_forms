// The shortest app-side form of the mapping when the server sends codes: the
// error enum carries the code, and a small helper of the app turns "these are
// my errors" into the field's serverError callback.
import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_errors_fixtures.dart';

abstract interface class ServerCoded {
  int? get code;
}

/// The helper an app writes once and uses in every form: it turns a list of
/// the field's own errors into the field's `serverError` callback, matching
/// them to the server's errors by code.
E? Function(Object) claims<E extends ServerCoded>(List<E> mine) =>
    (error) => error is ValidationError
        ? mine.where((e) => e.code == error.code).firstOrNull
        : null;

enum ProviderError implements ServerCoded {
  nameIsNullOrEmpty(Codes.nameIsNullOrEmpty),
  nameIsTooLong(Codes.nameIsTooLong),
  descriptionIsNullOrEmpty(Codes.descriptionIsNullOrEmpty),
  descriptionIsTooLong(Codes.descriptionIsTooLong),
  addressIsNullOrEmpty(Codes.addressIsNullOrEmpty),
  addressIsTooLong(Codes.addressIsTooLong),
  locationIsNull(Codes.locationIsNull),
  locationLatitudeIsOutOfRange(Codes.locationLatitudeIsOutOfRange),
  locationLongitudeIsOutOfRange(Codes.locationLongitudeIsOutOfRange),
  ratingIsInvalid(null); // local only

  const ProviderError(this.code);
  @override
  final int? code;
}

class ProviderForm extends AdvancedFormController {
  ProviderForm() {
    registerFields([name, description, address, location]);
  }

  final name = AdvancedTextFieldController<ProviderError>(
    validator: filled(ProviderError.nameIsNullOrEmpty),
    serverError: claims([
      ProviderError.nameIsNullOrEmpty,
      ProviderError.nameIsTooLong,
    ]),
  );
  final description = AdvancedTextFieldController<ProviderError>(
    validator: filled(ProviderError.descriptionIsNullOrEmpty),
    serverError: claims([
      ProviderError.descriptionIsNullOrEmpty,
      ProviderError.descriptionIsTooLong,
    ]),
  );
  final address = AdvancedTextFieldController<ProviderError>(
    validator: filled(ProviderError.addressIsNullOrEmpty),
    serverError: claims([
      ProviderError.addressIsNullOrEmpty,
      ProviderError.addressIsTooLong,
    ]),
  );
  final location = AdvancedFieldController<(double, double)?, ProviderError>(
    initialValue: null,
    serverError: claims([
      ProviderError.locationIsNull,
      ProviderError.locationLatitudeIsOutOfRange,
      ProviderError.locationLongitudeIsOutOfRange,
    ]),
  );
}

void main() {
  test('one line per field replaces the switch over codes', () {
    final form = ProviderForm();
    final unclaimed = form.assignServerErrors(const [
      ValidationError(Codes.addressIsTooLong, 'too long', 'Address'),
      ValidationError(Codes.locationIsNull, 'null', 'Location'),
      ValidationError(Codes.providerLimitReached, 'limit', ''),
    ]);
    expect(form.address.error, ProviderError.addressIsTooLong);
    expect(form.location.error, ProviderError.locationIsNull);
    expect(form.name.error, isNull);
    expect(unclaimed, hasLength(1));
  });
}
