import 'dart:async';

import 'package:advanced_forms/src/field/advanced_field_controller.dart';
import 'package:advanced_forms/src/form/advanced_form_state.dart';
import 'package:advanced_forms/src/validation_mode.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

part 'autosave.dart';
part 'child_wiring.dart';
part 'relations.dart';

/// A parent of multiple [AdvancedFieldController]s. Manages group validation,
/// tracks changes, and cleans up the resources it owns.
///
/// A form is a tree: it is the root of its own tree, its direct leaves are
/// fields, and its subtrees are subforms. Most methods broadcast to the whole
/// tree. Cycles are not supported and not checked against.
class AdvancedFormController
    with ChangeNotifier, _ChildWiring, _Relations
    implements ValueListenable<AdvancedFormState> {
  /// Creates a new [AdvancedFormController].
  ///
  /// A [validationMode] given here is this form's own: a parent form's mode
  /// does not replace it.
  AdvancedFormController({
    this.debugName = '',
    this.validateAll = false,
    ValidationMode? validationMode,
  })  : _ownMode = validationMode,
        _value = AdvancedFormState(
          validationMode: validationMode ?? ValidationMode.manual,
        );

  /// A label you can log to tell nested subforms apart. The package never reads
  /// it.
  final String debugName;

  /// When true, any field's change re-runs the sync validator across the tree.
  /// See [revalidateSync].
  @override
  final bool validateAll;

  AdvancedFormState _value;

  @override
  AdvancedFormState get value => _value;

  bool _isDisposed = false;

  /// Whether this controller has been disposed. Once true it stays true;
  /// disposed controllers are not to be reused.
  @override
  bool get isDisposed => _isDisposed;

  // Internals with no public surface.
  // Explicit type — inference would widen the error type from dynamic to Object.
  final Set<AdvancedFieldController<dynamic, dynamic>> _ownedFields = {};
  final Set<AdvancedFormController> _ownedSubforms = {};
  // Conditional sections: the `enabled` closure and its last result.
  // Re-evaluated whenever a value in this tree changes; attaches and detaches.
  final Map<AdvancedFormController, _SubformCondition> _subformConditions = {};
  // The `jsonKey` each subform was added with, kept while it is taken out by
  // hand, for the next addSubform.
  final Map<AdvancedFormController, String> _subformKeys = {};

  // The subforms that are saved, with their keys: those that are attached.
  // One that its `enabled` condition switched off, or that was taken out with
  // removeSubform, keeps its key, but is not saved until it is back.
  Iterable<MapEntry<AdvancedFormController, String>> get _savedSubforms =>
      _subformKeys.entries.where((entry) => value.subforms.contains(entry.key));

  // The subforms a draft is put back into: the saved ones, and the sections
  // that are switched off, which a draft made by hand or by an older version
  // of the app may still hold.
  Iterable<MapEntry<AdvancedFormController, String>> get _restoredSubforms =>
      _subformKeys.entries.where(
        (entry) =>
            value.subforms.contains(entry.key) ||
            _subformConditions.containsKey(entry.key),
      );
  final Set<_Autosave> _autosaves = {};

  // null: follow the parent form's mode. Non-null: this form manages its own.
  ValidationMode? _ownMode;

  // This form's own on/off switch and what the parent last sent.
  // validationEnabled is true only when both are on.
  var _ownEnabled = true;
  var _parentEnabled = true;

  /// Registers [fields] as this form's own fields and takes ownership of them,
  /// disposing them when this form is disposed. Their current values become the
  /// [AdvancedFormState.wasModified] baseline.
  ///
  /// The tree's mode is applied to new fields immediately. Removed fields stop
  /// validating unless they have their own mode.
  ///
  /// Replaces any earlier registration: those fields stop validating and
  /// notifying, but are still disposed with this form.
  ///
  /// Throws a [StateError] if this form or any of the [fields] has already been
  /// disposed — disposed controllers cannot be reused.
  void registerFields(List<AdvancedFieldController<dynamic, dynamic>> fields) {
    if (isDisposed) {
      throw StateError(
        'Cannot register fields on a disposed AdvancedFormController.',
      );
    }
    if (fields.any((field) => field.isDisposed)) {
      throw StateError(
        'Cannot register a disposed AdvancedFieldController.',
      );
    }

    _runChildCleanups();
    for (final field in value.fields) {
      if (!fields.contains(field)) {
        // enabled: true keeps a field's own mode; others get disabled, same as
        // if they were never registered.
        field.applyValidationMode(ValidationMode.manual, enabled: true);
      }
    }
    // value.fields is replaced but _ownedFields keeps growing on purpose —
    // deregistered fields stop participating but are still disposed with the form.
    _setState(value.copyWith(fields: fields));

    _ownedFields.addAll(fields);
    _initialFieldsState = getFieldValues();
    _wireChildren();
    _publishValidationMode(value.validationMode);
    _recomputeWasModified();
    _onValuesChanged.notifyListeners();
  }

  /// Returns this form's own field values, excluding subforms'.
  @override
  List<dynamic> getFieldValues() =>
      value.fields.map<dynamic>((f) => f.value.value).toList();

  /// The values of the tree as JSON.
  ///
  /// Every field with a `jsonKey` is saved under it, through its
  /// [AdvancedFieldController.valueToJson], and every subform that was added
  /// with a `jsonKey` as a nested map. A field or subform without one is left
  /// out, which is how a password stays out of the draft.
  ///
  /// A section that its `enabled` condition has switched off is left out, and
  /// so is a subform taken out with [removeSubform]: the map holds what is
  /// part of the form now. This form still keeps the values of such a
  /// section, so they are saved again once it is back.
  ///
  /// What the map is for is up to the app. For a draft that outlives the app,
  /// pass it to `jsonEncode` and keep the string wherever the app keeps
  /// things; the package stores nothing. [restoreValues] reads it back.
  ///
  /// Throws a [StateError] when two children of one form share a key, or a
  /// field with a key holds a value that is not JSON and has no `jsonCodec`.
  ///
  /// An override adds to this map, as a form that saves a list of subforms
  /// does, so it calls `super`.
  @mustCallSuper
  Map<String, Object?> valuesToJson() {
    final json = <String, Object?>{};
    void put(String key, Object? value) {
      if (json.containsKey(key)) {
        throw StateError(
          'Two children of this form have the jsonKey "$key". Each must be '
          'unique within its form.',
        );
      }
      json[key] = value;
    }

    for (final field in value.fields) {
      if (field.jsonKey case final key?) {
        final Object? fieldJson = field.valueToJson();
        if (!_isJson(fieldJson)) {
          throw StateError(
            'Field "$key" holds a ${field.fieldValue.runtimeType}, which is '
            'not JSON. Give the field a jsonCodec, or a toJson for one '
            'option if it is a select.',
          );
        }
        put(key, fieldJson);
      }
    }
    for (final MapEntry(key: subform, value: key) in _savedSubforms) {
      put(key, subform.valuesToJson());
    }
    return json;
  }

  // Stricter than jsonEncode, which also writes any object that has a toJson
  // method: such an object comes back as a map, which its field cannot take.
  static bool _isJson(Object? value) => switch (value) {
        null || bool() || String() => true,
        // NaN and the infinities have no JSON.
        num() => value.isFinite,
        List() => value.every(_isJson),
        Map() => value.keys.every((key) => key is String) &&
            value.values.every(_isJson),
        _ => false,
      };

  // Set by the parent around its call to this form's restoreValues(): make one
  // pass and leave the repeating to the form the app called.
  bool _restoringInParent = false;
  // Whether this pass repeats an earlier one, which already said in debug
  // what it skipped.
  bool _repeatedPass = false;

  /// Puts back what [valuesToJson] saved. Every value is written with
  /// [AdvancedFieldController.prefill]: nothing validates, no field counts as
  /// edited, and read-only fields are left alone.
  ///
  /// [json] is what `jsonDecode` returned, or the same data from another
  /// source, such as a [RestorationBucket], whose maps are
  /// `Map<Object?, Object?>`: fields, codecs and overrides of this method in
  /// subforms are given it as `jsonDecode` would have.
  ///
  /// Saved data can come from an older version of the app, so this never
  /// throws over it.
  /// Anything that is not a map is ignored, and so is a key the form no
  /// longer has. A field whose key is missing, or whose value no longer fits,
  /// keeps what it has. So does a field or a subform whose own restore
  /// throws, and in a debug build the error goes to
  /// [FlutterError.reportError]. An override of this method on the form you
  /// call it on is your own code: what it throws reaches you.
  ///
  /// The order of fields does not matter, and neither do the app's own
  /// reactions to a restored value: when a relation clears a field that was
  /// already put back, the values are read again until nothing changes. A
  /// subclass that overrides this must therefore do the same thing when it is
  /// called twice with the same [json]. It calls `super`, which puts back the
  /// fields and subforms.
  @mustCallSuper
  void restoreValues(Object? json) {
    if (json is! Map || isDisposed) {
      return;
    }
    if (_restoringInParent) {
      _restoreOnce(json);
      return;
    }
    final draft = _asDecoded(json);

    // One pass per field in the tree is enough for any chain of relations; the
    // limit only stops a listener that rewrites its own field from looping
    // forever.
    var before = _savedValues();
    for (var pass = 0; pass <= before.length; pass++) {
      _repeatedPass = pass > 0;
      _restoreOnce(draft);
      final after = _savedValues();
      if (const DeepCollectionEquality().equals(before, after)) {
        break;
      }
      before = after;
    }
  }

  // The draft as jsonDecode would have given it, whatever its source: a
  // RestorationBucket, for one, gives maps as Map<Object?, Object?>, which a
  // field holding a Map<String, dynamic> cannot take, and a codec that casts
  // to one throws on. Maps with string keys and lists are copied, the rest is
  // kept as it is.
  static Map<Object?, Object?> _asDecoded(Map<Object?, Object?> json) =>
      json.keys.every((key) => key is String)
          ? <String, Object?>{
              for (final MapEntry(:key, :value)
                  in json.cast<String, Object?>().entries)
                key: _valueAsDecoded(value),
            }
          : json;

  static Object? _valueAsDecoded(Object? json) => switch (json) {
        Map() => _asDecoded(json),
        List() => [for (final item in json) _valueAsDecoded(item)],
        _ => json,
      };

  void _restoreOnce(Map<Object?, Object?> json) {
    for (final field in value.fields) {
      final key = field.jsonKey;
      if (key == null || !json.containsKey(key)) {
        continue;
      }
      if (_holdsAlready(field, key, json[key])) {
        continue;
      }
      // A codec that throws could not decode the saved value. The field
      // then keeps what it has, as it does for a value of the wrong type.
      try {
        field.restoreValue(json[key]);
      } catch (err, st) {
        _reportRestoreError(
          err,
          st,
          'restoring field "$key" from the saved value ${json[key]}',
        );
      }
    }
    for (final MapEntry(key: subform, value: key)
        in _restoredSubforms.toList()) {
      if (json.containsKey(key)) {
        subform
          .._restoringInParent = true
          .._repeatedPass = _repeatedPass;
        // An override of restoreValues() that could not read its saved section,
        // which then keeps what it has, as a field does.
        try {
          subform.restoreValues(json[key]);
        } catch (err, st) {
          _reportRestoreError(
            err,
            st,
            'restoring subform "$key" from the saved value ${json[key]}',
          );
        } finally {
          subform._restoringInParent = false;
        }
      }
    }
  }

  // Whether the field holds the saved value already, from an earlier pass:
  // writing it again would run the codec and every listener of the field for
  // nothing. This only saves work, so a field whose current value cannot be
  // encoded is restored all the same; the throw is the field's or its
  // codec's, not the draft's, and is reported as such.
  bool _holdsAlready(
    AdvancedFieldController<dynamic, dynamic> field,
    String key,
    Object? saved,
  ) {
    try {
      return const DeepCollectionEquality().equals(field.valueToJson(), saved);
    } catch (err, st) {
      _reportRestoreError(
          err, st, 'encoding the current value of field "$key"');
      return false;
    }
  }

  // Reported in debug builds only, where a throw is more likely a mistake in
  // a codec or an override than an old draft, and once rather than on every
  // pass.
  void _reportRestoreError(Object err, StackTrace st, String context) {
    if (kDebugMode && !_repeatedPass) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: err,
          stack: st,
          library: 'advanced_forms',
          context: ErrorDescription(context),
        ),
      );
    }
  }

  // Every value restoreValues() may write or the app's listeners may change in
  // answer, flat, so that its length counts the fields: this tree's fields,
  // and those of sections that are switched off, which the tree does not
  // listen to.
  List<Object?> _savedValues() => [
        for (final field in value.fields) field.fieldValue,
        for (final subform in {
          ...value.subforms,
          for (final MapEntry(key: subform) in _restoredSubforms) subform,
        })
          ...subform._savedValues(),
      ];

  /// Calls [save] with [valuesToJson] whenever a value in the tree changes, and
  /// returns a function that stops it.
  ///
  /// The save comes right after the change, in a microtask: once the
  /// listeners of the change have run, relations included, so it holds what
  /// they changed in answer. Changes made together, such as those of
  /// [resetAll] or [restoreValues], are saved once. A change that leaves
  /// [valuesToJson] as it was, such as one of a field without a `jsonKey`, is
  /// not saved. A test reads what was saved after `await pumpEventQueue()`.
  ///
  /// [save] may be async, such as a file or a request. Each save then waits
  /// for the one before it to end, so two never run at once and the newest
  /// values are saved last. Values that change meanwhile are saved once,
  /// right after. What [save] throws, at once or later, goes to
  /// [FlutterError.reportError].
  ///
  /// With a [debounce], [save] waits instead until the values have been
  /// still for that long, and a save that is still waiting is made at once
  /// when the app leaves the foreground. Whatever the wait, a save that is
  /// waiting when this form is disposed is made then, so a draft is not lost
  /// to it.
  ///
  /// Stopping drops a waiting save instead. A save in progress cannot be
  /// dropped: the future the stop function returns completes when it has
  /// ended. Before deleting the draft of a form that was just submitted,
  /// stop and await that future.
  ///
  /// ```dart
  /// final stopAutosave = form.autosave(
  ///   (json) => prefs.setString('onboarding', jsonEncode(json)),
  ///   debounce: const Duration(milliseconds: 300),
  /// );
  /// ```
  ///
  /// Throws a [StateError] if this form has already been disposed, and
  /// whatever [valuesToJson] throws for this form as it is now.
  Future<void> Function() autosave(
    FutureOr<void> Function(Map<String, Object?> json) save, {
    Duration debounce = Duration.zero,
  }) {
    if (isDisposed) {
      throw StateError(
        'Cannot autosave a disposed AdvancedFormController.',
      );
    }
    // Now rather than at the first change: a key used twice or a value that
    // is not JSON is a mistake in the form, and should be seen where it is
    // made.
    valuesToJson();
    final autosave = _Autosave(this, save, debounce);
    _autosaves.add(autosave);
    return () {
      if (_autosaves.remove(autosave)) {
        return autosave.stop();
      }
      // Stopped already, or by dispose(), whose last write may still be in
      // progress.
      return autosave.idle;
    };
  }

  /// Recursively validates every field and subform, and reports whether all of
  /// them ended up valid.
  ///
  /// Every field validates, so awaiting this is the guarantee that the
  /// values were checked; [AdvancedFormState.canSubmit] is only a snapshot of
  /// what is already known. Fields and subforms run concurrently and none is
  /// short-circuited.
  ///
  /// [AdvancedFormState.validationMode] is neither consulted nor changed; every
  /// field runs, including ones the user never touched. Returns `true` for a
  /// subtree with [AdvancedFormState.validationEnabled] false, `false` once
  /// disposed.
  ///
  /// Every call runs each field's sync validator again on its current value.
  /// Calling this again while async validators are in flight does not start
  /// them a second time — each field awaits its own round, so a double-tapped
  /// submit button makes one set of async calls.
  Future<bool> validate() => isDisposed ? Future.value(false) : _runValidate();

  /// Re-runs the **sync** validator on every leaf field in the tree that its
  /// mode and the interaction guarantee allow.
  ///
  /// Deliberately not [validate]: a sibling's edit does not change a field's
  /// own value, so async validation is not re-run. Read-only fields are
  /// included — freezing a value does not stop its rule from being re-evaluated.
  @override
  void revalidateSync() => _broadcast(
        (field) => field.revalidateSync(),
        (subform) => subform.revalidateSync(),
      );

  /// Marks all leaf fields as readonly.
  void markReadOnly() => _broadcast(
        (field) => field.markReadOnly(),
        (subform) => subform.markReadOnly(),
      );

  /// Unmarks all leaf fields as readonly.
  void unmarkReadOnly() => _broadcast(
        (field) => field.unmarkReadOnly(),
        (subform) => subform.unmarkReadOnly(),
      );

  /// Sets validation mode for this tree and passes it to subforms. Subforms
  /// with their own mode keep it. Does not trigger validation by itself.
  void setValidationMode(ValidationMode mode) {
    _ownMode = mode;
    _publishValidationMode(mode);
  }

  /// Applies the parent's mode and enabled flag; this form's own mode wins if set.
  @internal
  void applyValidationMode(ValidationMode mode, {required bool enabled}) {
    _parentEnabled = enabled;
    _publishValidationMode(_ownMode ?? mode);
  }

  /// Resets all leaf fields to their initial states, including the fields of
  /// sections added with `enabled` that are switched off.
  void resetAll() {
    final switchedOff = [
      for (final section in _subformConditions.keys)
        if (!value.subforms.contains(section)) section,
    ];
    _broadcast(
      (field) => field.reset(),
      (subform) => subform.resetAll(),
    );
    for (final section in switchedOff) {
      section.resetAll();
    }
    if (switchedOff.isNotEmpty) {
      // Nobody listens to a section that is off, yet its values are in
      // valuesToJson.
      _onValuesChanged.notifyListeners();
    }
  }

  /// Sets the errors of a server response on the fields they belong to, and
  /// returns the ones no field claims, for a message about the form as a
  /// whole.
  ///
  /// Every field in the tree is asked through the `mapServerErrors` callback
  /// it was created with, first about each error alone: an error the field
  /// answers to is its own. Then it is asked about all of its own errors
  /// together, and what it answers is set as with
  /// [AdvancedFieldController.setError]. Several fields may claim the same
  /// error.
  ///
  /// Nothing is cleared: a field that claims no error keeps the state it has.
  /// Only fields that [validate] covers are asked, which leaves out detached
  /// subforms and subtrees with validation switched off; their errors are
  /// returned with the rest.
  ///
  /// ```dart
  /// final rest = form.assignServerErrors(failure.validationErrors);
  /// if (rest.isNotEmpty) showError(rest.first.message);
  /// ```
  @useResult
  List<E> assignServerErrors<E extends Object>(Iterable<E> errors) {
    if (isDisposed) {
      return errors.toList();
    }

    // Collected first and set afterwards, so a callback that throws leaves
    // the form as it was.
    final fields = _validatedFields().toList();
    // The errors each field claimed, in the order they came.
    final claimed = <AdvancedFieldController<dynamic, Object?>, List<Object>>{};
    final unclaimed = <E>[];
    for (final error in errors) {
      var isClaimed = false;
      for (final field in fields) {
        if (field.serverErrorFor([error]) != null) {
          (claimed[field] ??= []).add(error);
          isClaimed = true;
        }
      }
      if (!isClaimed) {
        unclaimed.add(error);
      }
    }
    // What each field shows for all of its errors together.
    final shown = {
      for (final MapEntry(key: field, value: own) in claimed.entries)
        field: field.serverErrorFor(own),
    };
    for (final MapEntry(key: field, value: error) in shown.entries) {
      if (error != null) {
        field.setError(error);
      }
    }
    return unclaimed;
  }

  // The fields validate() covers: those of this form and of its attached
  // subforms, without the subtrees that have validation switched off.
  Iterable<AdvancedFieldController<dynamic, dynamic>> _validatedFields() sync* {
    if (!value.validationEnabled) {
      return;
    }
    yield* value.fields;
    for (final subform in value.subforms) {
      yield* subform._validatedFields();
    }
  }

  /// Clears all errors on all leaf fields.
  void clearErrors() => _broadcast(
        (field) => field.clearErrors(),
        (subform) => subform.clearErrors(),
      );

  /// Adds an owned subform to the current form and takes ownership of it,
  /// disposing it when this form is disposed. A noop if [form] is already a
  /// subform.
  ///
  /// Ownership outlives [removeSubform]: a detached subform is still disposed
  /// with this form, the same way a deregistered field is.
  ///
  /// [enabled] is a shortcut over calling this and [removeSubform] yourself,
  /// for a section that follows a value in the form:
  ///
  /// ```dart
  /// addSubform(invoice, enabled: () => needsInvoice.fieldValue);
  /// addSubform(company, enabled: () => type.fieldValue == CustomerType.company);
  /// ```
  ///
  /// It is evaluated now and again whenever a value anywhere in this form's
  /// tree changes. While it is true the section is attached; when it turns
  /// false the section is detached, as with [removeSubform]: it leaves
  /// `validate`, `canSubmit`, `getFieldValues` and every other broadcast. This
  /// form owns the section either way, so its values stay in its fields and
  /// are there again when it comes back, while its errors are cleared on the
  /// way out — and it is disposed with this form. Two things still reach a
  /// section that is off, because they are about its values: [resetAll] and
  /// [valuesToJson].
  ///
  /// Which to use: [enabled] when the decision is a function of the form's
  /// own values; the two calls by hand when it comes from outside the form —
  /// a route argument, a service — because the condition is not re-evaluated
  /// for those. The two do not fight: the last call by hand wins. A manual
  /// [removeSubform] detaches the section *and drops the condition*, so the
  /// section stays out until the next [addSubform]; a plain [addSubform]
  /// attaches it for good; [addSubform] with a new [enabled] replaces the
  /// condition.
  ///
  /// [jsonKey] is the key [form] is saved under in [valuesToJson]. A subform
  /// that never had one is not saved. [form] keeps its key when it is taken
  /// out with [removeSubform], so a plain [addSubform] brings it back under the
  /// same key; another [jsonKey] replaces it.
  ///
  /// Throws a [StateError] if either controller has already been disposed —
  /// disposed controllers cannot be reused.
  void addSubform(
    AdvancedFormController form, {
    bool Function()? enabled,
    String? jsonKey,
  }) {
    if (isDisposed) {
      throw StateError(
        'Cannot add a subform to a disposed AdvancedFormController.',
      );
    }
    if (form.isDisposed) {
      throw StateError(
        'Cannot add a disposed AdvancedFormController as a subform.',
      );
    }
    if (jsonKey != null) {
      _subformKeys[form] = jsonKey;
    }
    if (enabled == null) {
      // "Attaches it for good": the condition it had no longer applies.
      _subformConditions.remove(form);
      if (value.subforms.contains(form)) {
        return;
      }
      _attach(form);
      _onValuesChanged.notifyListeners();
      return;
    }

    // A condition given again replaces the previous one.
    _subformConditions.remove(form);
    _ownedSubforms.add(form);
    final result = enabled();
    _subformConditions[form] = (enabled: enabled, last: result);
    if (result) {
      if (!value.subforms.contains(form)) {
        _attach(form);
        _onValuesChanged.notifyListeners();
      }
    } else if (value.subforms.contains(form)) {
      _detach(form);
      _onValuesChanged.notifyListeners();
    }
  }

  void _attach(AdvancedFormController form) {
    _runChildCleanups();
    // value.subforms is what participates; _ownedSubforms is what gets disposed.
    _setState(value.copyWith(subforms: {...value.subforms, form}));
    _ownedSubforms.add(form);
    _wireChildren();
    _publishValidationMode(value.validationMode);
    _recomputeWasModified();
  }

  void _detach(AdvancedFormController form) {
    _runChildCleanups();
    _setState(value.copyWith(subforms: {...value.subforms}..remove(form)));
    _wireChildren();
    _recomputeWasModified();
  }

  @override
  void _applySubformConditions() {
    // A copy: the map is written while it is walked.
    for (final MapEntry(key: form, value: (:enabled, :last))
        in _subformConditions.entries.toList()) {
      final next = enabled();
      if (next == last) {
        continue;
      }
      _subformConditions[form] = (enabled: enabled, last: next);
      if (next) {
        _attach(form);
      } else {
        // The section left because its switch went off: keep the values for
        // its return, but not the red marks of a section that no longer applies.
        _detach(form);
        form.clearErrors();
      }
    }
  }

  /// Detaches an owned subform: it stops validating, notifying and counting
  /// towards this form's state. A noop if [form] was not a subform. Drops the
  /// `enabled` condition [form] was attached with, if any.
  ///
  /// While it is out, [form] is not saved in [valuesToJson] nor put back by
  /// [restoreValues]. It keeps the `jsonKey` it was added with, which a plain
  /// [addSubform] uses again.
  ///
  /// Does not dispose [form] — this form still owns it and disposes it in
  /// [dispose], so a detached subform can be re-attached with [addSubform].
  ///
  /// Throws a [StateError] if this form has already been disposed — disposed
  /// controllers cannot be reused.
  void removeSubform(AdvancedFormController form) {
    if (isDisposed) {
      throw StateError(
        'Cannot remove a subform from a disposed AdvancedFormController.',
      );
    }
    _subformConditions.remove(form);
    if (!value.subforms.contains(form)) {
      return;
    }
    _detach(form);
    _onValuesChanged.notifyListeners();
  }

  /// Turns validation for this whole subtree on or off — above every mode.
  /// See [AdvancedFormState.validationEnabled].
  ///
  /// Throws a [StateError] if this form has already been disposed — disposed
  /// controllers cannot be reused.
  void setValidationEnabled(bool validationEnabled) {
    if (isDisposed) {
      throw StateError(
        'Cannot change validation on a disposed AdvancedFormController.',
      );
    }
    if (validationEnabled == _ownEnabled) {
      return;
    }
    _ownEnabled = validationEnabled;
    _publishValidationMode(value.validationMode);
  }

  @override
  void dispose() {
    // While the fields still hold their values.
    // A copy: the save callback may stop this autosave or start another.
    for (final autosave in _autosaves.toList()) {
      // Detached, not stopped: values that wait for a write in progress are
      // the form's last, and are still written after it.
      autosave
        ..flush()
        ..detach();
    }
    _autosaves.clear();
    _isDisposed = true;
    _runChildCleanups();
    _runRelationCleanups();
    _subformConditions.clear();
    _subformKeys.clear();
    for (final field in _ownedFields) {
      field.dispose();
    }
    _ownedFields.clear();
    // Detached subforms are disposed too, and one a caller disposed itself is
    // skipped rather than disposed twice.
    for (final subform in _ownedSubforms) {
      if (!subform.isDisposed) {
        subform.dispose();
      }
    }
    _ownedSubforms.clear();
    _onValuesChanged.dispose();
    _onStatusChanged.dispose();
    super.dispose();
  }

  Future<bool> _runValidate() async {
    // Disabled subtrees skip validation, same as canSubmit ignores them —
    // so validate() and canSubmit always agree.
    if (!value.validationEnabled) {
      return true;
    }

    final results = await Future.wait<bool>([
      for (final field in value.fields) field.validate(),
      for (final subform in value.subforms) subform.validate(),
    ]);

    return results.every((result) => result);
  }

  // The only place mode and enabled reach this tree's children.
  void _publishValidationMode(ValidationMode mode) {
    final enabled = _ownEnabled && _parentEnabled;
    final enabledChanged = enabled != value.validationEnabled;

    if (mode != value.validationMode || enabledChanged) {
      _setState(
        value.copyWith(validationMode: mode, validationEnabled: enabled),
      );
    }

    // Always sent to children — they may have changed even if mode did not.
    // Already-correct children ignore it, so this is cheap.
    for (final field in value.fields) {
      field.applyValidationMode(mode, enabled: enabled);
    }
    for (final subform in value.subforms) {
      subform.applyValidationMode(mode, enabled: enabled);
    }

    if (enabledChanged) {
      for (final field in value.fields) {
        if (enabled) {
          field.revalidateSync();
        } else {
          field.clearErrors();
        }
      }
    }
  }

  // Calls each subform's method instead of flattening allFields, so
  // subclasses that override still run.
  void _broadcast(
    void Function(AdvancedFieldController<dynamic, dynamic> field) onField,
    void Function(AdvancedFormController subform) onSubform,
  ) {
    // Copies: a field's reset can switch a conditional section off, and the
    // section must still get its turn.
    final fields = value.fields.toList();
    final subforms = value.subforms.toList();
    fields.forEach(onField);
    subforms.forEach(onSubform);
  }

  @override
  void _setState(AdvancedFormState newValue) {
    if (_isDisposed || newValue == _value) {
      return;
    }
    _value = newValue;
    notifyListeners();
  }
}

/// The `enabled` closure of a conditional subform and its last result.
typedef _SubformCondition = ({bool Function() enabled, bool last});
