import 'package:advanced_forms/src/field/advanced_field_controller.dart';
import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

/// A specialization of [AdvancedFieldController] for a single choice of [V] from a
/// list of [options].
class AdvancedSingleSelectFieldController<V, E extends Object>
    extends AdvancedFieldController<V?, E> {
  /// Creates a new [AdvancedSingleSelectFieldController].
  ///
  /// [toJson] turns one option into JSON for saving, such as its id. Without
  /// it an enum is saved by name and anything else as it is. Nothing has to
  /// turn it back: [restoreValue] looks the saved option up in [options].
  AdvancedSingleSelectFieldController({
    required super.initialValue,
    super.validator,
    super.asyncValidation,
    super.focusNode,
    required List<V> options,
    super.name,
    super.jsonKey,
    Object? Function(V option)? toJson,
  })  : _options = List.unmodifiable(options),
        _optionToJson = toJson;

  final Object? Function(V option)? _optionToJson;

  // A saved option that could not be looked up yet because [options] was
  // empty. It waits here for the list, and stays in [valueToJson] meanwhile so
  // that a save made before the list arrives does not erase it.
  Object? _awaitingOptions;

  var _jsonRevision = 0;

  @internal
  @override
  int get jsonRevision => _jsonRevision;

  // What waits is part of what [valueToJson] returns and no part of the
  // value, so the form hears of its change by the revision.
  void _await(Object? json) {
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
  /// A selected value that is not on the new list is cleared, on behalf of
  /// the program: like [prefill], this does not count as the user having
  /// edited the field, so an untouched field stays untouched and shows no
  /// error until [validate]. A read-only field is cleared too, because a
  /// value that is not on the list cannot be shown. On a field the user has
  /// edited, the sync validator runs again under the field's mode, so a
  /// `notNull` rule reports the vanished choice at once.
  ///
  /// Listeners are notified even when the value did not change, so a widget
  /// listing [options] rebuilds.
  ///
  /// Throws a [StateError] if this field has already been disposed.
  void setOptions(List<V> options) {
    if (isDisposed) {
      throw StateError(
        'Cannot set options on a disposed AdvancedSingleSelectFieldController.',
      );
    }
    _options = List.unmodifiable(options);
    final current = fieldValue;
    if (current != null && !_options.contains(current)) {
      // Not the override: a choice that waits for the list outlives this.
      super.prefill(null, force: true);
    }
    final awaited = _awaitingOptions;
    if (awaited != null && _options.isNotEmpty) {
      _await(null);
      // Forced: the choice was taken before the field was frozen.
      _selectSaved(awaited, force: true);
    }
    revalidateSync();
    notifyListeners();
  }

  // A write that is refused changes nothing, the waiting choice included.
  @override
  void setValue(V? newValue, {bool force = false}) {
    final revision = _jsonRevision;
    final before = value;
    if (!value.readOnly || force) {
      _await(null);
    }
    super.setValue(newValue, force: force);
    _notifyOfJsonAlone(revision, before);
  }

  @override
  void prefill(V? newValue, {bool force = false}) {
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

  /// The selected option as JSON: what `toJson` makes of it, an enum's name,
  /// or the option itself.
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
        switch (fieldValue) {
          null => null,
          final option => _encode(option),
        };
  }

  // Whether an option is JSON as it is saved without a toJson: a text, a
  // number, a boolean, an enum (saved by name), a list or a map. A type as
  // wide as Object can only be told by its value, which the form checks
  // when it saves.
  bool get _optionsCanBeJson =>
      <V>[] is List<String?> ||
      <V>[] is List<num?> ||
      <V>[] is List<bool?> ||
      <V>[] is List<Enum?> ||
      <V>[] is List<List<Object?>?> ||
      <V>[] is List<Map<String, Object?>?> ||
      <String>[] is List<V>;

  /// Selects the option that [valueToJson] saved, with [prefill]. If it is no
  /// longer in [options], nothing is selected: the field does not go back to
  /// its initial value, which the user may have changed on purpose.
  ///
  /// While [options] is empty there is nothing to look the option up in, so it
  /// waits for the next [setOptions] that brings a list, and [valueToJson] goes
  /// on returning it until then.
  @override
  void restoreValue(Object? json) {
    if (value.readOnly) {
      return;
    }
    if (json == null) {
      prefill(null);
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

  void _selectSaved(Object json, {required bool force}) {
    for (final option in options) {
      if (const DeepCollectionEquality().equals(_encode(option), json)) {
        super.prefill(option, force: force);
        return;
      }
    }
    // The choice is gone; what was selected before it was made is not a choice
    // of the user's.
    super.prefill(null, force: force);
  }

  /// Sets the value of the field to the [option].
  ///
  /// The [option] must be `null` (to clear the selection) or one of [options].
  void select(V? option) {
    assert(
      option == null || options.contains(option),
      'Cannot select $option because it is not one of the available options.',
    );
    setValue(option);
  }
}
