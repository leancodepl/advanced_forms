// A form kept in Flutter's state restoration data with RestorableFormValues.
import 'package:advanced_forms/advanced_forms.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class SignUpForm extends AdvancedFormController {
  SignUpForm() {
    registerFields([email, note, password]);
  }

  final email = AdvancedTextFieldController<String>(jsonKey: 'email');
  final note = AdvancedTextFieldController<String>(jsonKey: 'note');
  // No jsonKey: not kept.
  final password = AdvancedTextFieldController<String>();
}

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({
    super.key,
    this.formFirst = false,
    this.changeOnDispose = false,
  });

  // Which of the two dispose() disposes first.
  final bool formFirst;
  // Leaves a write waiting when the two are disposed.
  final bool changeOnDispose;

  @override
  State<SignUpScreen> createState() => SignUpScreenState();
}

class SignUpScreenState extends State<SignUpScreen> with RestorationMixin {
  final form = SignUpForm();
  late final values = RestorableFormValues(form);

  @override
  String get restorationId => 'sign-up';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) =>
      registerForRestoration(values, 'form');

  @override
  void dispose() {
    if (widget.changeOnDispose) {
      form.note.setValue('last');
    }
    if (widget.formFirst) {
      form.dispose();
      values.dispose();
    } else {
      values.dispose();
      form.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

SignUpForm formOf(WidgetTester tester) =>
    tester.state<SignUpScreenState>(find.byType(SignUpScreen)).form;

Future<void> pumpScreen(WidgetTester tester, [SignUpScreen? screen]) =>
    tester.pumpWidget(
      RootRestorationScope(
        restorationId: 'root',
        child: screen ?? const SignUpScreen(),
      ),
    );

void main() {
  testWidgets('every change comes back after a restart, not only the first', (
    tester,
  ) async {
    await pumpScreen(tester);
    // Typed letter by letter, as the user does: only the first letter
    // changes the form's own state.
    for (final email in ['j', 'ja', 'jane@x.pl']) {
      formOf(tester).email.setValue(email);
      await tester.pump();
    }
    formOf(tester)
      ..note.setValue('call me')
      ..password.setValue('hunter2');
    await tester.pump();

    final before = formOf(tester);
    await tester.restartAndRestore();

    final form = formOf(tester);
    expect(form, isNot(same(before)));
    expect(form.email.fieldValue, 'jane@x.pl');
    expect(form.note.fieldValue, 'call me');
    // No jsonKey, so nothing of it is kept.
    expect(form.password.fieldValue, '');
  });

  testWidgets('a new form with no restoration data keeps its values', (
    tester,
  ) async {
    await pumpScreen(tester);
    expect(formOf(tester).email.fieldValue, '');
    expect(formOf(tester).value.wasModified, isFalse);
  });

  testWidgets('data the engine sends while the screen lives is matched', (
    tester,
  ) async {
    await pumpScreen(tester);
    final untouched = await tester.getRestorationData();
    formOf(tester)
      ..email.setValue('jane@x.pl')
      ..password.setValue('hunter2');
    await tester.pump();
    final filled = await tester.getRestorationData();
    final form = formOf(tester);

    await tester.restoreFrom(untouched);
    expect(formOf(tester), same(form));
    expect(form.email.fieldValue, '');
    // A field without a key is not in the data, so it keeps its value, as a
    // TextField without a restorationId does.
    expect(form.password.fieldValue, 'hunter2');

    await tester.restoreFrom(filled);
    expect(form.email.fieldValue, 'jane@x.pl');

    // Data with nothing for the screen: the values it lacks are put back.
    await tester.restoreFrom(TestRestorationData.empty);
    expect(form.email.fieldValue, '');
    expect(form.password.fieldValue, 'hunter2');
  });

  for (final formFirst in [false, true]) {
    testWidgets(
        'the form and the property may be disposed in either order '
        '(formFirst: $formFirst)', (tester) async {
      await pumpScreen(
        tester,
        SignUpScreen(formFirst: formFirst, changeOnDispose: true),
      );
      formOf(tester).email.setValue('jane@x.pl');
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('works where there is no restoration scope', (tester) async {
    await tester.pumpWidget(const SignUpScreen());
    formOf(tester).email.setValue('jane@x.pl');
    await tester.pump();
    expect(formOf(tester).email.fieldValue, 'jane@x.pl');

    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
