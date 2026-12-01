import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_helpers.dart';

void main() {
  group('read-only', () {
    test('unmarkReadOnly lets the value change again', () {
      final field = TestField(initialValue: initialValue);
      addTearDown(field.dispose);

      field
        ..markReadOnly()
        ..unmarkReadOnly()
        ..setValue(5);

      expect(field.value.readOnly, isFalse);
      expect(field.fieldValue, 5);
    });
  });

  group('dispose', () {
    test('validate() on a disposed field completes false', () async {
      final field = TestField(initialValue: initialValue)..dispose();

      expect(await field.validate(), isFalse);
    });
  });

  group('form switch', () {
    test('a field given its own mode inside a disabled form stays manual', () {
      final field = TestField(initialValue: initialValue);
      final form = AdvancedFormController()..registerFields([field]);
      addTearDown(form.dispose);

      form.setValidationEnabled(false);
      field.setValidationMode(ValidationMode.onUserInteraction);

      expect(field.value.validationMode, ValidationMode.manual);
    });
  });

  group('prefill', () {
    test('drops the async verdict, so validate() asks again', () async {
      final (:field, :validated) = makeAsyncField(mode: ValidationMode.manual);
      addTearDown(field.dispose);

      await field.validate();
      expect(validated, const [initialValue]);

      field.prefill(initialValue);
      await field.validate();

      expect(validated, const [initialValue, initialValue]);
    });
  });

  group('subscribeToFields', () {
    test('a new subscription replaces the old one', () {
      var calls = 0;
      final firstDependency = TestField(initialValue: initialValue);
      final secondDependency = TestField(initialValue: initialValue);
      final field = TestField(
        initialValue: initialValue,
        validator: (_) {
          calls++;
          return null;
        },
      )..setValidationMode(ValidationMode.onUserInteraction);
      addTearDown(() {
        field.dispose();
        firstDependency.dispose();
        secondDependency.dispose();
      });

      field
        ..setValue(1)
        ..subscribeToFields([firstDependency])
        ..subscribeToFields([secondDependency]);
      final before = calls;

      firstDependency.setValue(1);
      expect(calls, before, reason: 'the old dependency must be dropped');

      secondDependency.setValue(1);
      expect(calls, before + 1);
    });
  });

  group('AdvancedMultiSelectFieldController.setOptions', () {
    test('re-runs the sync validator on an edited field', () {
      final field = AdvancedMultiSelectFieldController<String, TestError>(
        initialValue: const {},
        options: const ['a', 'b'],
        validator: (value) => value.isEmpty ? TestError.valueRequired : null,
      )..setValidationMode(ValidationMode.onUserInteraction);
      addTearDown(field.dispose);

      field.addValue('a');
      expect(field.error, isNull);

      field.setOptions(const ['b']);

      expect(field.fieldValue, isEmpty);
      expect(field.error, TestError.valueRequired);
    });
  });

  group('error reporting', () {
    late List<FlutterErrorDetails> reported;

    setUp(() {
      reported = [];
      final previous = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);
    });

    test('a throwing failureToError is reported', () async {
      final (:field, validated: _) = makeAsyncField(
        mode: ValidationMode.manual,
        result: () => throw Exception('server down'),
        onFailure: (_, __) async {},
        failureToError: (_, __) => throw StateError('mapper'),
      );
      addTearDown(field.dispose);

      await field.validate();

      expect(field.value.status, FieldStatus.failedValidation);
      expect(
        reported.map((d) => d.exception),
        contains(isA<StateError>()),
      );
    });

    test('a validator throwing on a dependency change is reported', () async {
      var explode = false;
      final field = TestField(
        initialValue: initialValue,
        validator: (_) => explode ? throw StateError('boom') : null,
      )..setValidationMode(ValidationMode.onUserInteraction);
      addTearDown(field.dispose);

      field.setValue(1);
      explode = true;
      field.revalidateSync();
      await pumpEventQueue();

      expect(reported.single.exception, isA<StateError>());
    });
  });

  group('supplied focus node', () {
    testWidgets('a notification without a focus change is not a blur',
        (tester) async {
      var calls = 0;
      final node = FocusNode();
      addTearDown(node.dispose);
      final field = TestField(
        initialValue: initialValue,
        focusNode: node,
        validator: (_) {
          calls++;
          return null;
        },
      )..setValidationMode(ValidationMode.onUnfocus);
      addTearDown(field.dispose);

      await tester.pumpWidget(Focus(focusNode: node, child: const SizedBox()));
      field.setValue(1);
      final before = calls;

      // Notifies the node's listeners although it never had focus.
      node.canRequestFocus = false;
      await tester.pump();

      expect(calls, before);
    });

    testWidgets('a disposed field stops listening to the node', (tester) async {
      var calls = 0;
      final node = FocusNode();
      addTearDown(node.dispose);
      final field = TestField(
        initialValue: initialValue,
        focusNode: node,
        validator: (_) {
          calls++;
          return null;
        },
      )..setValidationMode(ValidationMode.onUnfocus);

      await tester.pumpWidget(Focus(focusNode: node, child: const SizedBox()));
      node.requestFocus();
      await tester.pump();
      field
        ..setValue(1)
        ..dispose();
      final before = calls;

      node.unfocus();
      await tester.pump();

      expect(calls, before);
    });
  });
}
