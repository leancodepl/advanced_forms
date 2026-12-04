// A server that sends a field path and a message for the user. The fields'
// error type is String.
import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

class FieldMessage {
  const FieldMessage(this.path, this.message);
  final String path;
  final String message;
}

class AddressForm extends AdvancedFormController {
  AddressForm() {
    registerFields([street, city]);
  }

  final street = AdvancedTextFieldController<String>(
    serverError: (e) => switch (e) {
      FieldMessage(path: 'address.street', :final message) => message,
      _ => null,
    },
  );
  final city = AdvancedTextFieldController<String>(
    serverError: (e) => switch (e) {
      FieldMessage(path: 'address.city', :final message) => message,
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
      FieldMessage(path: 'email', :final message) => message,
      _ => null,
    },
  );
  // A cross-field rule: the server reports it once, both fields show it.
  final start = AdvancedTextFieldController<String>(
    serverError: (e) => switch (e) {
      FieldMessage(path: 'dateRange', :final message) => message,
      _ => null,
    },
  );
  final end = AdvancedTextFieldController<String>(
    serverError: (e) => switch (e) {
      FieldMessage(path: 'dateRange', :final message) => message,
      _ => null,
    },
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
