import 'package:advanced_forms/src/field/advanced_field_controller.dart';
import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

/// A specialization of [AdvancedFieldController] for a multiple choice of [V] values.
class AdvancedMultiSelectFieldController<V, E extends Object>
    extends AdvancedFieldController<Set<V>, E> {
  /// Creates a new [AdvancedMultiSelectFieldController].
  ///
  /// [toJson] turns one option into JSON for saving, such as its id. Without
  /// it an enum is saved by name and anything else as it is. Nothing has to
  /// turn it back: [restoreValue] looks the saved options up in [options].
  AdvancedMultiSelectFieldController({
    required Set<V> initialValue,
    super.validator,
    super.asyncValidation,
    super.focusNode,
    required List<V> options,
    super.name,
    super.jsonKey,
    Object? Function(V option)? toJson,
  })  : _options = List.unmodifiable(options),
        _optionToJson = toJson,
        super(initialValue: Set.of(initialValue));

  final Object? Function(V option)? _optionToJson;

  // Saved options that could not be looked up yet because [options] was
  // empty. See the single select.
  List<Object?>? _awaitingOptions;

  var _jsonRevision = 0;

  @internal
  @override
  int get jsonRevision => _jsonRevision;

  // What waits is part of what [valueToJson] returns and no part of the
  // value, so the form hears of its change by the revision.
  void _await(List<Object?>? json) {
    if (!identical(_awaitingOptions, json)) {
      _awaitingOptions = json;
      _jsonRevision++;
    }
  }

  // After a change that may have dropped or set what waits: tells the
  // listeners if that is all that changed, as nothing else would.
  void _notifyOfJsonAlone(int revision, Object before) {
    if (_jsonRevision != revision && value == before && !isDisposed) {
      notifyListeners();
    }
  }

  List<V> _options;

  /// The options to select from. The field keeps its own copy; replace it
  /// with [setOptions].
  List<V> get options => _options;

  /// Replaces [options], for a list that depends on another field or arrives
  /// from the server after the field was created.
  ///
  /// Selected values that are not on the new list are dropped, on behalf of
  /// the program: like [prefill], this does not count as the user having
  /// edited the field, so an untouched field stays untouched and shows no
  /// error until [validate]. A read-only field is pruned too, because a
  /// value that is not on the list cannot be shown. On a field the user has
  /// edited, the sync validator runs again under the field's mode.
  ///
  /// Listeners are notified even when the value did not change, so a widget
  /// listing [options] rebuilds.
  ///
  /// Throws a [StateError] if this field has already been disposed.
  void setOptions(List<V> options) {
    if (isDisposed) {
      throw StateError(
        'Cannot set options on a disposed AdvancedMultiSelectFieldController.',
      );
    }
    _options = List.unmodifiable(options);
    final kept = fieldValue.where(_options.contains).toSet();
    if (kept.length != fieldValue.length) {
      // Not the override: choices that wait for the list outlive this.
      super.prefill(kept, force: true);
    }
    final awaited = _awaitingOptions;
    if (awaited != null && _options.isNotEmpty) {
      _await(null);
      // Forced: the choices were taken before the field was frozen.
      _selectSaved(awaited, force: true);
    }
    revalidateSync();
    notifyListeners();
  }

  // A write that is refused changes nothing, the waiting choices included.
  @override
  void setValue(Set<V> newValue, {bool force = false}) {
    final revision = _jsonRevision;
    final before = value;
    if (!value.readOnly || force) {
      _await(null);
    }
    super.setValue(newValue, force: force);
    _notifyOfJsonAlone(revision, before);
  }

  @override
  void prefill(Set<V> newValue, {bool force = false}) {
    final revision = _jsonRevision;
    final before = value;
    if (!value.readOnly || force) {
      _await(null);
    }
    super.prefill(newValue, force: force);
    _notifyOfJsonAlone(revision, before);
  }

  @override
  void reset() {
    final revision = _jsonRevision;
    final before = value;
    _await(null);
    super.reset();
    _notifyOfJsonAlone(revision, before);
  }

  Object? _encode(V option) => switch (_optionToJson) {
        final toJson? => toJson(option),
        null => option is Enum ? option.name : option,
      };

  /// The selected options as a JSON list: what `toJson` makes of each, an
  /// enum's name, or the option itself.
  ///
  /// They are listed in the order of [options], whatever order they were picked
  /// in, as [restoreValue] selects them, so a restored field gives back the
  /// list it was restored from. A value that is not in [options] comes last.
  ///
  /// Throws a [StateError] when the options are not JSON themselves, such as
  /// a class from an API, and no `toJson` was given. The type decides, not
  /// the value, so the mistake shows before an option is picked.
  @override
  Object? valueToJson() {
    if (_optionToJson == null && !_optionsCanBeJson) {
      throw StateError(
        'Field "${jsonKey ?? name ?? '<unnamed>'}" has options of type $V, '
        'which are not JSON. Give the field a toJson that turns one option '
        'into JSON, such as its id.',
      );
    }
    return _awaitingOptions ??
        [
          for (final option in options)
            if (fieldValue.contains(option)) _encode(option),
          for (final option in fieldValue)
            if (!options.contains(option)) _encode(option),
        ];
  }

  // Whether an option is JSON as it is saved without a toJson. See the
  // single select.
  bool get _optionsCanBeJson =>
      <V>[] is List<String?> ||
      <V>[] is List<num?> ||
      <V>[] is List<bool?> ||
      <V>[] is List<Enum?> ||
      <V>[] is List<List<Object?>?> ||
      <V>[] is List<Map<String, Object?>?> ||
      <String>[] is List<V>;

  /// Selects the options that [valueToJson] saved, with [prefill]. Options that
  /// are no longer in [options] are dropped, and if none is left nothing is
  /// selected: the field does not go back to its initial value, which the user
  /// may have changed on purpose.
  ///
  /// While [options] is empty there is nothing to look them up in, so they wait
  /// for the next [setOptions] that brings a list, and [valueToJson] goes on
  /// returning them until then.
  @override
  void restoreValue(Object? json) {
    if (json is! List || value.readOnly) {
      return;
    }
    final revision = _jsonRevision;
    final before = value;
    if (options.isEmpty) {
      _await(json);
    } else {
      _await(null);
      _selectSaved(json, force: false);
    }
    _notifyOfJsonAlone(revision, before);
  }

  void _selectSaved(List<Object?> json, {required bool force}) {
    const equality = DeepCollectionEquality();
    super.prefill(
      {
        for (final option in options)
          if (json.any((saved) => equality.equals(_encode(option), saved)))
            option,
      },
      force: force,
    );
  }

  /// Toggles the given [value].
  void toggleElement(V value) {
    if (fieldValue.contains(value)) {
      removeValue(value);
    } else {
      addValue(value);
    }
  }

  /// Adds the given [value].
  ///
  /// The [value] must be one of [options].
  void addValue(V value) {
    assert(
      options.contains(value),
      'Cannot add $value because it is not one of the available options.',
    );
    setValue({...fieldValue}..add(value));
  }

  /// Removes the given [value].
  void removeValue(V value) {
    setValue({...fieldValue}..remove(value));
  }
}
