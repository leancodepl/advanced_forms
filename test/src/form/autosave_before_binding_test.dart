// autosave started before the binding exists, as for a form made before
// runApp. Nothing in main() before the testWidgets call starts the binding.
import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final field = AdvancedTextFieldController<String>(jsonKey: 'a');
  final form = AdvancedFormController()..registerFields([field]);
  final writes = <Map<String, Object?>>[];
  form.autosave(writes.add, debounce: const Duration(seconds: 5));

  testWidgets('still writes when the app leaves the foreground', (t) async {
    field.setValue('x');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(writes.single, {'a': 'x'});
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    form.dispose();
  });
}
