import 'dart:async';

import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_helpers.dart';

/// Starts [future] and returns a getter for its value once it completes.
bool? Function() _capture(Future<bool> future) {
  bool? value;
  unawaited(future.then((v) => value = v));
  return () => value;
}

void main() {
  testWidgets('a sync error stops the round in flight from leaving a verdict',
      (tester) async {
    final validator = ValidatorMock();
    final (:field, :validated) = makeAsyncField(
      mode: ValidationMode.manual,
      validatorDelay: const Duration(milliseconds: 100),
      validator: validator.call,
    );

    final first = _capture(field.validate());
    await tester.pump(const Duration(milliseconds: 20));

    validator.validationResult = TestError.malformed;
    final second = _capture(field.validate());
    await tester.pump();
    expect(second(), isFalse);
    expect(first(), isFalse);

    // Let the aborted round's validator finish.
    await tester.pump(const Duration(milliseconds: 100));

    validator.validationResult = null;
    final third = _capture(field.validate());
    await tester.pump(const Duration(milliseconds: 100));

    expect(third(), isTrue);
    expect(
      validated,
      const [initialValue, initialValue],
      reason: 'the aborted round must not count as a verdict',
    );
    field.dispose();
  });

  testWidgets('validate() during the debounce runs the validator once',
      (tester) async {
    final (:field, :validated) = makeAsyncField(
      validatorDelay: const Duration(milliseconds: 200),
    );

    field.setValue(1);
    final result = _capture(field.validate());
    // Past both the 50 ms debounce and the 200 ms validator.
    await tester.pump(const Duration(milliseconds: 300));

    expect(result(), isTrue);
    expect(validated, const [1]);
    field.dispose();
  });

  testWidgets('validate() does not wait out the debounce', (tester) async {
    final (:field, :validated) = makeAsyncField(
      debounce: const Duration(seconds: 10),
    );

    field.setValue(1);
    final result = _capture(field.validate());
    // A moment, nowhere near the 10 s debounce.
    await tester.pump(const Duration(milliseconds: 1));

    expect(result(), isTrue);
    expect(validated, const [1]);
    field.dispose();
  });

  testWidgets('a finished round leaves no timeout timer behind',
      (tester) async {
    final field = TestField(
      initialValue: initialValue,
      asyncValidation: AsyncValidation(
        validator: (_) async => null,
        timeout: const Duration(seconds: 5),
      ),
    );

    final result = _capture(field.validate());
    await tester.pump();

    expect(result(), isTrue);
    field.dispose();
  });

  testWidgets('a dependency change does not end a pending round',
      (tester) async {
    final (:field, validated: _) = makeAsyncField();

    field.setValue(1);
    expect(field.value.status, FieldStatus.pending);

    field.revalidateSync();
    await tester.pump();

    expect(field.value.status, FieldStatus.pending);
    field.dispose();
    // Let the cancelled debounce settle so no timer is left behind.
    await tester.pump(const Duration(milliseconds: 100));
  });
}
