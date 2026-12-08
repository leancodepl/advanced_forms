// A server that sends error codes, with the code kept on the error enum and a
// generic helper that builds the field's `mapServerErrors` callback from a list.
import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_errors_fixtures.dart';

abstract interface class ServerCoded {
  int? get code;
}

/// Returns a `mapServerErrors` callback that answers with the first error
/// from [mine] whose code is the code of a server error.
E? Function(List<Object>) claims<E extends ServerCoded>(List<E> mine) {
  return (errors) {
    final codes = errors.whereType<ValidationError>().map((e) => e.code);
    return mine.where((e) => codes.contains(e.code)).firstOrNull;
  };
}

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
    mapServerErrors: claims([
      ProviderError.nameIsNullOrEmpty,
      ProviderError.nameIsTooLong,
    ]),
  );
  final description = AdvancedTextFieldController<ProviderError>(
    validator: filled(ProviderError.descriptionIsNullOrEmpty),
    mapServerErrors: claims([
      ProviderError.descriptionIsNullOrEmpty,
      ProviderError.descriptionIsTooLong,
    ]),
  );
  final address = AdvancedTextFieldController<ProviderError>(
    validator: filled(ProviderError.addressIsNullOrEmpty),
    mapServerErrors: claims([
      ProviderError.addressIsNullOrEmpty,
      ProviderError.addressIsTooLong,
    ]),
  );
  final location = AdvancedFieldController<(double, double)?, ProviderError>(
    initialValue: null,
    mapServerErrors: claims([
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

  test('of several errors a field shows the one it lists first', () {
    final form = ProviderForm();
    final unclaimed = form.assignServerErrors(const [
      ValidationError(Codes.nameIsTooLong, 'too long', 'Name'),
      ValidationError(Codes.nameIsNullOrEmpty, 'empty', 'Name'),
    ]);
    expect(form.name.error, ProviderError.nameIsNullOrEmpty);
    expect(unclaimed, isEmpty);
  });
}
