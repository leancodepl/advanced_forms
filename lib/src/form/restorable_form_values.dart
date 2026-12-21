import 'dart:async';

import 'package:advanced_forms/src/form/advanced_form_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Keeps the values of [form] in Flutter's state restoration data, so they
/// come back when the system has killed the app in the background, as the
/// text of a `TextField` with a `restorationId` does.
///
/// Register it in the `restoreState` of a [State] with [RestorationMixin]:
///
/// ```dart
/// class _SignUpScreenState extends State<SignUpScreen> with RestorationMixin {
///   final form = SignUpForm();
///   late final _values = RestorableFormValues(form);
///
///   @override
///   String get restorationId => 'sign-up';
///
///   @override
///   void restoreState(RestorationBucket? oldBucket, bool initialRestore) =>
///       registerForRestoration(_values, 'form');
///
///   @override
///   void dispose() {
///     _values.dispose();
///     form.dispose();
///     super.dispose();
///   }
/// }
/// ```
///
/// What is kept is the form's [AdvancedFormController.valuesToJson]: the fields
/// with a `jsonKey` and the subforms added with one, so a field without a key,
/// such as a password, is not. They are written to the restoration data after
/// every change, once the listeners of the change have run, as
/// [AdvancedFormController.autosave] writes them. Flutter sends them to the
/// engine at the end of the next frame, as it sends a `TextField`'s text, or at
/// once when no frame is coming.
///
/// Not a [RestorableChangeNotifier] over the form: the form notifies its own
/// listeners when its state changes, not on every value, so only some changes
/// would be kept.
///
/// When the engine sends other restoration data while the screen is alive,
/// the values with a key are put back to what they were when this was
/// registered and then restored from that data, so they match it, while a
/// field without a key keeps its value, as a `TextField` without a
/// `restorationId` does.
///
/// The form stays yours: this neither makes it nor disposes it, and the two
/// may be disposed in either order.
class RestorableFormValues extends RestorableProperty<Object?> {
  /// Creates a property that keeps the values of [form].
  RestorableFormValues(this.form);

  /// The form whose values are kept.
  final AdvancedFormController form;

  // Set at the first registration: the values before any restoration data,
  // and the autosave that marks this property changed.
  Map<String, Object?>? _initial;
  Future<void> Function()? _stopAutosave;

  @override
  Object? createDefaultValue() => null;

  @override
  Object? fromPrimitives(Object? data) => data;

  @override
  Object? toPrimitives() => form.valuesToJson();

  @override
  void initWithValue(Object? value) {
    if (_initial case final initial?) {
      // Registered again: the engine sent other data, which may lack keys
      // that the form has values for.
      form.restoreValues(initial);
    } else {
      _initial = form.valuesToJson();
    }
    form.restoreValues(value);
    _stopAutosave ??= form.autosave((_) {
      notifyListeners();
      // The restoration data goes to the engine at the end of a frame, and
      // a value can change without one, such as the last one before the app
      // goes to the background. This sends it now if no frame is coming.
      ServicesBinding.instance.restorationManager.flushData();
    });
  }

  @override
  void dispose() {
    // Nothing waits for a write here: the restoration data is written in
    // the call, so this only stops listening.
    unawaited(_stopAutosave?.call());
    _stopAutosave = null;
    super.dispose();
  }
}
