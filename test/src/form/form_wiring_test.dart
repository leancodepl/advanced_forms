import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

import '../field/field_test_helpers.dart';
import 'form_test_helpers.dart';

void main() {
  group('wiring', () {
    late AdvancedFormController form;
    late AdvancedFormController subform;
    late TestField field;
    late TestField subformField;

    setUp(() {
      form = AdvancedFormController();
      subform = AdvancedFormController();
      field = TestField(initialValue: initialValue);
      subformField = TestField(initialValue: initialValue);
      subform.registerFields([subformField]);
      // Runs last: disposes what the form did not take over in the test.
      addTearDown(() {
        if (!subform.isDisposed) {
          subform.dispose();
        }
        if (!field.isDisposed) {
          field.dispose();
        }
      });
      addTearDown(form.dispose);
    });

    group('listeners', () {
      test('a deregistered field no longer notifies the form', () {
        final other = TestField(initialValue: initialValue);
        form
          ..registerFields([field, other])
          ..registerFields([other]);
        final calls = countCalls(form.onValuesChanged);

        field.setValue(1);
        expect(calls(), 0);

        other.setValue(1);
        expect(calls(), 1);
      });

      test('a removed subform no longer notifies the form', () {
        form
          ..addSubform(subform)
          ..removeSubform(subform);
        final calls = countCalls(form.onValuesChanged);

        subformField.setValue(1);

        expect(calls(), 0);
      });

      test('adding a subform does not duplicate field listeners', () {
        form
          ..registerFields([field])
          ..addSubform(subform);
        final calls = countCalls(form.onValuesChanged);

        field.setValue(1);

        expect(calls(), 1);
      });

      test('removing a subform does not duplicate field listeners', () {
        form
          ..registerFields([field])
          ..addSubform(subform)
          ..removeSubform(subform);
        final calls = countCalls(form.onValuesChanged);

        field.setValue(1);

        expect(calls(), 1);
      });
    });

    group('subforms', () {
      test('attaching a modified subform marks the form modified', () {
        subformField.setValue(5);
        expect(subform.value.wasModified, isTrue);

        form.addSubform(subform);

        expect(form.value.wasModified, isTrue);
      });

      test('a false condition detaches an attached subform', () {
        form
          ..addSubform(subform)
          ..addSubform(subform, enabled: () => false);

        expect(form.value.subforms, isNot(contains(subform)));
      });
    });

    group('validation switch', () {
      test('a deregistered field keeps its own mode', () {
        field.setValidationMode(ValidationMode.onUserInteraction);
        form
          ..registerFields([field])
          ..registerFields([]);

        expect(field.value.validationMode, ValidationMode.onUserInteraction);
      });

      test('re-enabling validation brings the errors back', () {
        final invalid = TestField(
          initialValue: initialValue,
          validator: (value) => value > 0 ? TestError.malformed : null,
        );
        form
          ..registerFields([invalid])
          ..setValidationMode(ValidationMode.onUserInteraction);

        invalid.setValue(1);
        expect(invalid.error, TestError.malformed);

        form.setValidationEnabled(false);
        expect(invalid.error, isNull);

        form.setValidationEnabled(true);
        expect(invalid.error, TestError.malformed);
      });
    });
  });

  group('validateAll', () {
    late TestField source;
    late TestField dependent;

    AdvancedFormController makeForm({bool? validateAll}) {
      final validatingForm = validateAll == null
          ? AdvancedFormController(
              validationMode: ValidationMode.onUserInteraction,
            )
          : AdvancedFormController(
              validationMode: ValidationMode.onUserInteraction,
              validateAll: validateAll,
            );
      source = TestField(initialValue: initialValue);
      dependent = TestField(
        initialValue: initialValue,
        validator: (_) => source.fieldValue > 0 ? TestError.unavailable : null,
      );
      validatingForm.registerFields([source, dependent]);
      addTearDown(validatingForm.dispose);
      dependent.setValue(1);
      return validatingForm;
    }

    test('is off by default: a sibling edit does not revalidate', () {
      makeForm();

      source.setValue(1);

      expect(dependent.error, isNull);
    });

    test('when on, a sibling edit revalidates the others', () {
      makeForm(validateAll: true);

      source.setValue(1);

      expect(dependent.error, TestError.unavailable);
    });
  });
}
