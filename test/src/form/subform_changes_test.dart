import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

class SectionForm extends AdvancedFormController {
  SectionForm() {
    registerFields([text]);
  }

  final text = AdvancedTextFieldController<String>();
}

class SwitchedForm extends AdvancedFormController {
  SwitchedForm() {
    registerFields([enabled]);
    addSubform(section, enabled: () => enabled.fieldValue);
  }

  final enabled = AdvancedBooleanFieldController<String>();
  final section = SectionForm();
}

void main() {
  group('a subform added or removed by hand', () {
    test('fires onValuesChanged on its form and on every ancestor', () {
      final leaf = SectionForm();
      final mid = AdvancedFormController();
      final root = AdvancedFormController()..addSubform(mid);
      var onMid = 0;
      var onRoot = 0;
      mid.onValuesChanged.addListener(() => onMid++);
      root.onValuesChanged.addListener(() => onRoot++);

      mid.addSubform(leaf);
      expect((onMid, onRoot), (1, 1));

      mid.removeSubform(leaf);
      expect((onMid, onRoot), (2, 2));
    });

    test('is not announced when nothing changed', () {
      final section = SectionForm();
      final form = AdvancedFormController()..addSubform(section);
      var heard = 0;
      form.onValuesChanged.addListener(() => heard++);

      form
        ..addSubform(section) // already attached
        ..removeSubform(SectionForm()); // never was

      expect(heard, 0);
    });

    test('keeps wasModified right up the tree', () {
      final leaf = SectionForm()..text.setValue('changed');
      final mid = AdvancedFormController();
      final root = AdvancedFormController()..addSubform(mid);

      mid.addSubform(leaf);
      expect(root.value.wasModified, isTrue);

      mid.removeSubform(leaf);
      expect(root.value.wasModified, isFalse);
    });

    test('a section that follows a switch is announced once per flip', () {
      final form = SwitchedForm();
      var heard = 0;
      form.onValuesChanged.addListener(() => heard++);

      form.enabled.setValue(true);
      expect(form.value.subforms, contains(form.section));
      expect(heard, 1);
    });

    test('a listener that adds and removes by hand settles', () {
      final toggle = AdvancedBooleanFieldController<String>();
      final section = SectionForm();
      final form = AdvancedFormController()..registerFields([toggle]);
      var heard = 0;
      form.onValuesChanged.addListener(() {
        heard++;
        if (toggle.fieldValue) {
          form.addSubform(section);
        } else {
          form.removeSubform(section);
        }
      });

      toggle.setValue(true);
      expect(form.value.subforms, contains(section));
      // The edit, then the attach it caused; the second call changes nothing.
      expect(heard, 2);
    });
  });

  group('resetAll', () {
    test('resets a section that the reset itself switches off', () {
      final form = SwitchedForm();
      form.enabled.setValue(true);
      form.section.text.setValue('typed');

      form.resetAll();

      expect(form.value.subforms, isNot(contains(form.section)));
      expect(form.section.text.fieldValue, '');
    });

    test('resets a section that is switched off already', () {
      final form = SwitchedForm();
      form.enabled.setValue(true);
      form.section.text.setValue('typed');
      form.enabled.setValue(false);

      form.resetAll();
      form.enabled.setValue(true);

      expect(form.section.text.fieldValue, '');
    });

    test('leaves a subform that was removed by hand alone', () {
      final section = SectionForm();
      final form = AdvancedFormController()..addSubform(section);
      section.text.setValue('typed');
      form
        ..removeSubform(section)
        ..resetAll();

      expect(section.text.fieldValue, 'typed');
    });

    test('still clears the errors of the section', () async {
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
      toggle.setValue(true);

      expect(required.error, isNull);
    });
  });

  group('a plain addSubform after addSubform with enabled', () {
    test('attaches the section for good', () {
      final form = SwitchedForm();
      form.enabled.setValue(true);

      form.addSubform(form.section);
      form.enabled.setValue(false);

      expect(form.value.subforms, contains(form.section));
    });

    test('attaches it for good also when the condition is off', () {
      final form = SwitchedForm()..addSubform(SectionForm());
      form.addSubform(form.section);
      expect(form.value.subforms, contains(form.section));

      form.enabled
        ..setValue(true)
        ..setValue(false);
      expect(form.value.subforms, contains(form.section));
    });
  });
}
