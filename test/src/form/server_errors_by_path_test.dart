// A server that sends a field path and a message for the user. The fields'
// error type is String.
import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

class FieldMessage {
  const FieldMessage(this.path, this.message);
  final String path;
  final String message;
}

/// Returns a `mapServerErrors` callback that answers with the message of the
/// first server error at [path].
String? Function(List<Object>) at(String path) => (errors) => errors
    .whereType<FieldMessage>()
    .where((error) => error.path == path)
    .map((error) => error.message)
    .firstOrNull;

class AddressForm extends AdvancedFormController {
  AddressForm() {
    registerFields([street, city]);
  }

  final street = AdvancedTextFieldController<String>(
    mapServerErrors: at('address.street'),
  );
  final city = AdvancedTextFieldController<String>(
    mapServerErrors: at('address.city'),
  );
}

class CheckoutForm extends AdvancedFormController {
  CheckoutForm() {
    registerFields([email, password, start, end]);
    addSubform(address);
  }

  final email = AdvancedTextFieldController<String>(
    mapServerErrors: at('email'),
  );
  // Shows every rule the password breaks, so its error is a list.
  final password = AdvancedTextFieldController<List<String>>(
    mapServerErrors: (errors) => [
      for (final error in errors.whereType<FieldMessage>())
        if (error.path == 'password') error.message,
    ],
  );
  // A cross-field rule: the server reports it once, both fields show it.
  final start = AdvancedTextFieldController<String>(
    mapServerErrors: at('dateRange'),
  );
  final end = AdvancedTextFieldController<String>(
    mapServerErrors: at('dateRange'),
  );
  final address = AddressForm();
}

void main() {
  test('paths reach subform fields, and two fields may claim one error', () {
    final form = CheckoutForm();
    final unclaimed = form.assignServerErrors(
      const [
        FieldMessage('email', 'Already registered'),
        FieldMessage('address.street', 'Unknown street'),
        FieldMessage('dateRange', 'End is before start'),
        FieldMessage('captcha', 'Try again'),
      ],
    );

    expect(form.email.error, 'Already registered');
    expect(form.address.street.error, 'Unknown street');
    expect(form.address.city.error, isNull);
    expect(form.start.error, 'End is before start');
    expect(form.end.error, 'End is before start');
    expect(unclaimed.map((e) => e.path), ['captcha']);
  });

  test('a field can show all of its errors at once', () {
    final form = CheckoutForm();
    final unclaimed = form.assignServerErrors(
      const [
        FieldMessage('password', 'Too short'),
        FieldMessage('email', 'Already registered'),
        FieldMessage('password', 'Needs a digit'),
      ],
    );

    expect(form.password.error, ['Too short', 'Needs a digit']);
    expect(form.email.error, 'Already registered');
    expect(unclaimed, isEmpty);
  });

  test('an empty list from a field means the error is not its own', () {
    final form = CheckoutForm();
    final unclaimed = form.assignServerErrors(
      const [FieldMessage('coupon', 'Expired')],
    );

    expect(form.password.error, isNull);
    expect(form.password.value.status, isNot(FieldStatus.invalid));
    expect(unclaimed, const [FieldMessage('coupon', 'Expired')]);
  });

  test('a subtree with validation switched off is not asked', () {
    final form = CheckoutForm();
    form.address.setValidationEnabled(false);
    final rest = form.assignServerErrors(
      const [
        FieldMessage('address.street', 'Unknown street'),
      ],
    );
    expect(form.address.street.error, isNull);
    expect(rest, hasLength(1));
    expect(form.value.canSubmit, isTrue);
  });

  test('a detached section is not offered anything', () {
    final form = CheckoutForm();
    form.removeSubform(form.address);
    final unclaimed = form.assignServerErrors(
      const [
        FieldMessage('address.street', 'Unknown street'),
      ],
    );
    expect(form.address.street.error, isNull);
    expect(unclaimed, hasLength(1));
  });

  test('two forms that share a response: chain them', () {
    final profile = CheckoutForm();
    final address = AddressForm();
    final rest = address.assignServerErrors(
      profile.assignServerErrors(
        const [
          FieldMessage('email', 'Taken'),
          FieldMessage('address.city', 'Unknown'),
          FieldMessage('captcha', 'x'),
        ],
      ),
    );
    expect(profile.email.error, 'Taken');
    // Both trees have a field for it; the first form asked takes it.
    expect(profile.address.city.error, 'Unknown');
    expect(address.city.error, isNull);
    expect(rest.map((e) => e.path), ['captcha']);
  });
}
