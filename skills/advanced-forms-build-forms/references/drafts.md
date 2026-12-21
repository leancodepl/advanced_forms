# Saving a draft

For a long form that should still be filled in after the app is killed. The package stores nothing: it gives the values as JSON and takes them back.

```dart
final email = AdvancedTextFieldController<MyError>(jsonKey: 'email');
final password = AdvancedTextFieldController<MyError>(); // no jsonKey: never saved
addSubform(address, jsonKey: 'address');

form.restoreValues(readDraft());                 // prefill; never throws over old or broken data
final stop = form.autosave(writeDraft);          // after restoreValues, or reading writes it back
form.autosave(writeDraft, debounce: const Duration(milliseconds: 300));
```

- **What is saved:** fields with a `jsonKey`, and subforms added with one, as nested maps. `name` plays no part. Keys are unique within one form; `valuesToJson()` throws on a duplicate. A section added with `enabled:` is saved on or off; one taken out with `removeSubform` is not, but keeps its key, so a plain `addSubform` saves it again (swapping one section for another).
- **`restoreValues(json)`** takes whatever `jsonDecode` returned, or the same data from another source (a `RestorationBucket` gives maps as `Map<Object?, Object?>`), and hands it to fields and codecs as `jsonDecode` would have. It writes with `prefill`: no validation, no errors, fields stay untouched, read-only fields are skipped. Unknown keys, missing keys, wrong types and a codec that throws are skipped; an option no longer in `options` is dropped from the choice (a single select ends empty, a multi-select keeps the rest; never the initial value); in a debug build the throw goes to `FlutterError.reportError`, so a `testWidgets` test that causes one on purpose calls `tester.takeException()`. Wrap only `jsonDecode` itself in a `try` for `FormatException`.
- **`autosave(save)`** calls `save(form.valuesToJson())` when a value changes or a subform is added or removed. The write comes in a microtask, after every listener of the change, relations included; changes made together (`resetAll()`, `restoreValues()`) are written once, and a test reads the write after an `await`. With a `debounce`, a waiting write is made at once when the app leaves the foreground; any waiting write is made on `dispose()`. `save` may be async (a file, a request): writes then run one at a time, the newest values last, and what it throws, at once or later, goes to `FlutterError.reportError`. The returned function stops it, drops a waiting write, and returns a `Future` that completes when a write in progress has ended.
- **Deleting the draft:** call the stop function first and await it, then delete. Otherwise the waiting write, the one in progress, or the one on `dispose()` puts it back. For "start over": stop, `form.resetAll()`, start `autosave` again, await the first stop, then delete.
- **Flutter's state restoration** (the screen back after the system killed the app in the background; dropped when the user closes the app): `late final values = RestorableFormValues(form);`, `registerForRestoration(values, 'form')` in `restoreState`, `values.dispose()` in `dispose`. It keeps what `valuesToJson()` gives after every change, with no debounce; the data reaches the engine at the end of the next frame, or at once when no frame is coming. Never a `RestorableChangeNotifier` over the form: the form notifies its listeners on state changes, not on every value. The app needs `restorationScopeId` and `Navigator.restorablePush` with a top-level route builder marked `@pragma('vm:entry-point')`.
- **State outside the form** (a wizard step): save it next to the form's JSON, `{'step': step, 'form': json}`, and write when it changes; `autosave` only watches the form. Read the two parts separately, so a draft without a step still fills the form, and after `restoreValues` take the step only if the wizard has it (a draft from another version may not): otherwise start at the first. The stop function does not stop that write: keep the function in a nullable field, set it to null when calling it, and write the step only while it is set, or a Back after the submit brings the draft back.

## Values that are not JSON

`String`, `num`, `bool` are saved as they are. Anything else needs a `jsonCodec`, a `Codec<T, Object?>` from `dart:convert`, including a typed list (its decoder returns `List<String>.from(json! as List)`). Write the codec once per type:

```dart
AdvancedFieldController<DateTime?, MyError>(
  jsonKey: 'birthDate',
  initialValue: null,
  jsonCodec: const DateCodec(),
);

class DateCodec extends Codec<DateTime?, Object?> {
  const DateCodec();

  @override
  Converter<DateTime?, Object?> get encoder => const _DateEncoder();

  @override
  Converter<Object?, DateTime?> get decoder => const _DateDecoder();
}

class _DateEncoder extends Converter<DateTime?, Object?> {
  const _DateEncoder();

  @override
  Object? convert(DateTime? input) => input?.toIso8601String();
}

class _DateDecoder extends Converter<Object?, DateTime?> {
  const _DateDecoder();

  @override
  DateTime? convert(Object? input) =>
      input == null ? null : DateTime.parse(input as String);
}
```

A field class of your own overrides `Object? valueToJson()` and `void restoreValue(Object? json)` instead; `restoreValue` ends in `prefill` and must forward `super.jsonKey` in its constructor. `restoreValue` and the codec may run more than once, so no side effects.

Selects take only `toJson: (option) => option.id`; an enum is saved by name without it, and options of a class must have it, or `valuesToJson()` and `autosave` throw before any option is picked. `restoreValues` looks the saved option up in `options`. A multi-select saves its options in the order of `options`, not the order they were picked in, so a restored form gives back the same JSON. While `options` is empty the choice waits for the first `setOptions` that brings a list, and stays in `valuesToJson()` meanwhile. If a relation resets another field when that choice is selected, keep the values around the call: `final before = form.valuesToJson(); field.setOptions(list); form.restoreValues(before);`.

## A list of subforms

Members have no fixed keys and do not exist when a draft is read. The form that owns the list adds them without a `jsonKey` and overrides three methods: `valuesToJson()` adds an array of `member.valuesToJson()`, `restoreValues()` grows or shrinks the list to the saved length and restores each member, `resetAll()` removes the members before calling `super`. `restoreValues` must change nothing when called twice with the same JSON, and reads the draft with patterns (`if (json case {'members': final List<Object?> saved})`), not casts: an older draft may lack the key. A subform whose override throws keeps what it has, the rest is restored, and debug builds report it; an override on the form you call `restoreValues` on throws to you. Both overrides call `super` (`@mustCallSuper`).

## After a restore

- No errors or statuses come back; call `validate()` for verdicts.
- Fields without a key are empty, so a user restored onto a late step can fail validation on an early one: on submit, go to the first step whose `value.canSubmit` is false.
- `wasModified` is true when the restored values differ from the initial ones; `resetAll()` goes back to the initial values, not to the draft.

Test a round trip through `jsonEncode` and `jsonDecode`, and expect `form.valuesToJson()` to equal what was restored.
