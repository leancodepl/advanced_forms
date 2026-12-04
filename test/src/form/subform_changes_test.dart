import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

class SectionForm extends AdvancedFormController {
  SectionForm() {
    registerFields([text]);
  }

  final text = AdvancedTextFieldController<String>();
}

/// A form whose [section] is attached only while [enabled] is checked.
class SwitchedForm extends AdvancedFormController {
  SwitchedForm() {
    registerFields([enabled]);
    addSubform(section, enabled: () => enabled.fieldValue);
  }

  final enabled = AdvancedBooleanFieldController<String>();
  final section = SectionForm();
}

void main() {
  group('onValuesChanged', () {
    test(
        'fires on the form and on every ancestor when a subform is added, '
        'and again when it is removed', () {
      final leaf = SectionForm();
      final mid = AdvancedFormController();
      final root = AdvancedFormController()..addSubform(mid);
      var onMid = 0;
      var onRoot = 0;
      mid.onValuesChanged.addListener(() => onMid++);
      root.onValuesChanged.addListener(() => onRoot++);

      mid.addSubform(leaf);
      expect(onMid, 1);
      expect(onRoot, 1);

      mid.removeSubform(leaf);
      expect(onMid, 2);
      expect(onRoot, 2);
    });

    test(
        'does not fire when addSubform gets a subform that is already '
        'attached', () {
      final section = SectionForm();
      final form = AdvancedFormController()..addSubform(section);
      var calls = 0;
      form.onValuesChanged.addListener(() => calls++);

      form.addSubform(section);

      expect(calls, 0);
    });

    test(
        'does not fire when removeSubform gets a subform that was never '
        'attached', () {
      final form = AdvancedFormController()..addSubform(SectionForm());
      var calls = 0;
      form.onValuesChanged.addListener(() => calls++);

      form.removeSubform(SectionForm());

      expect(calls, 0);
    });

    test('fires when addSubform attaches a section whose condition holds', () {
      final section = SectionForm();
      final form = AdvancedFormController();
      var calls = 0;
      form.onValuesChanged.addListener(() => calls++);

      form.addSubform(section, enabled: () => true);

      expect(form.value.subforms, contains(section));
      expect(calls, 1);
    });

    test(
        'fires when addSubform detaches an attached section whose condition '
        'no longer holds', () {
      final section = SectionForm();
      final form = AdvancedFormController()..addSubform(section);
      var calls = 0;
      form.onValuesChanged.addListener(() => calls++);

      form.addSubform(section, enabled: () => false);

      expect(form.value.subforms, isNot(contains(section)));
      expect(calls, 1);
    });

    test(
        'fires once, not twice, when a field edit switches a conditional '
        'section on', () {
      final form = SwitchedForm();
      var calls = 0;
      form.onValuesChanged.addListener(() => calls++);

      // One edit: the checkbox changes and the section is attached with it.
      form.enabled.setValue(true);

      expect(form.value.subforms, contains(form.section));
      expect(calls, 1);
    });

    test('does not loop when a listener itself adds or removes a subform', () {
      final toggle = AdvancedBooleanFieldController<String>();
      final section = SectionForm();
      final form = AdvancedFormController()..registerFields([toggle]);
      var calls = 0;
      form.onValuesChanged.addListener(() {
        calls++;
        if (toggle.fieldValue) {
          form.addSubform(section);
        } else {
          form.removeSubform(section);
        }
      });

      toggle.setValue(true);

      expect(form.value.subforms, contains(section));
      // Call 1: the checkbox edit; the listener attaches the section.
      // Call 2: that attach; the listener calls addSubform again, which
      // changes nothing, so there is no call 3.
      expect(calls, 2);
    });
  });

  group('wasModified of an ancestor', () {
    test(
        'becomes true when a subform with a changed field is added, and '
        'false again when that subform is removed', () {
      final leaf = SectionForm()..text.setValue('changed');
      final mid = AdvancedFormController();
      final root = AdvancedFormController()..addSubform(mid);
      expect(root.value.wasModified, isFalse);

      mid.addSubform(leaf);
      expect(root.value.wasModified, isTrue);

      mid.removeSubform(leaf);
      expect(root.value.wasModified, isFalse);
    });
  });

  group('resetAll', () {
    test(
        'resets the fields of a conditional section that is switched off by '
        'this very reset', () {
      final form = SwitchedForm();
      form.enabled.setValue(true);
      form.section.text.setValue('typed');

      // Resetting the checkbox to false detaches the section mid-reset.
      form.resetAll();

      expect(form.value.subforms, isNot(contains(form.section)));
      expect(form.section.text.fieldValue, '');
    });

    test(
        'resets the fields of a conditional section that was switched off '
        'before the reset', () {
      final form = SwitchedForm();
      form.enabled.setValue(true);
      form.section.text.setValue('typed');
      form.enabled.setValue(false);

      form.resetAll();

      // The old value must not come back when the section is switched on.
      form.enabled.setValue(true);
      expect(form.section.text.fieldValue, '');
    });

    test('clears the errors of a conditional section that is switched off',
        () async {
      final section = AdvancedFormController();
      final required = AdvancedTextFieldController<String>(
        validator: filled('required'),
      );
      section.registerFields([required]);
      final toggle = AdvancedBooleanFieldController<String>(initialValue: true);
      final form = AdvancedFormController()
        ..registerFields([toggle])
        ..addSubform(section, enabled: () => toggle.fieldValue);
      await form.validate();
      expect(required.error, 'required');

      toggle.setValue(false);
      form.resetAll();

      // The error must not come back when the section is switched on.
      toggle.setValue(true);
      expect(required.error, isNull);
    });

    test('does not touch a subform that was taken out with removeSubform', () {
      final section = SectionForm();
      final form = AdvancedFormController()..addSubform(section);
      section.text.setValue('typed');

      form
        ..removeSubform(section)
        ..resetAll();

      expect(section.text.fieldValue, 'typed');
    });
  });

  group('addSubform without enabled, for a section first added with enabled',
      () {
    test(
        'keeps a switched-on section attached after its condition turns '
        'false', () {
      final form = SwitchedForm();
      form.enabled.setValue(true);

      form.addSubform(form.section);
      form.enabled.setValue(false);

      expect(form.value.subforms, contains(form.section));
    });

    test(
        'attaches a switched-off section, and later changes of the '
        'condition do not detach it', () {
      final form = SwitchedForm();
      expect(form.value.subforms, isNot(contains(form.section)));

      form.addSubform(form.section);
      expect(form.value.subforms, contains(form.section));

      form.enabled
        ..setValue(true)
        ..setValue(false);
      expect(form.value.subforms, contains(form.section));
    });
  });
}
