// autosave in a plain unit test. No testWidgets in this file, so the
// binding is never started.
import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('autosave works where there is no binding', () async {
    final field = AdvancedTextFieldController<String>(jsonKey: 'a');
    final form = AdvancedFormController()..registerFields([field]);
    final writes = <Map<String, Object?>>[];
    form.autosave(writes.add, debounce: const Duration(milliseconds: 20));

    field.setValue('x');
    expect(writes, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(writes.single, {'a': 'x'});

    field.setValue('y');
    form.dispose();
    expect(writes.last, {'a': 'y'});
  });
}
