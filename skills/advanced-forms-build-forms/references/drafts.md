# Saving a draft

For a long form that should still be filled in after the app is killed. The package stores nothing: it gives the values as JSON and takes them back.

```dart
final email = AdvancedTextFieldController<MyError>(jsonKey: 'email');
final password = AdvancedTextFieldController<MyError>(); // no jsonKey: never saved
addSubform(address, jsonKey: 'address');

form.restore(readDraft());                       // prefill; never throws over old or broken data
final stop = form.autosave(writeDraft);          // after restore, or reading writes it back
form.autosave(writeDraft, debounce: const Duration(milliseconds: 300));
```

- **What is saved:** fields with a `jsonKey`, and subforms added with one, as nested maps. `name` plays no part. Keys are unique within one form; `toJson()` throws on a duplicate. A section added with `enabled:` is saved on or off; one taken out with `removeSubform` is not.
- **`restore(json)`** takes whatever `jsonDecode` returned. It writes with `prefill`: no validation, no errors, fields stay untouched, read-only fields are skipped. Unknown keys, missing keys, wrong types, vanished options and a throwing `fromJson` are skipped; in a debug build the throw goes to `FlutterError.reportError`, so a `testWidgets` test that causes one on purpose calls `tester.takeException()`. Wrap only `jsonDecode` itself in a `try` for `FormatException`.
- **`autosave(save)`** calls `save(form.toJson())` when a value changes or a subform is added or removed. With a `debounce`, a waiting write is made at once when the app leaves the foreground and on `dispose()`. The returned function stops it and drops a waiting write.
- **Deleting the draft:** call the stop function first, then delete. Otherwise the waiting write, or the one on `dispose()`, puts it back. For "start over": stop, `form.resetAll()`, start `autosave` again, then delete.
- **State outside the form** (a wizard step): save it next to the form's JSON, `{'step': step, 'form': json}`, and write when it changes; `autosave` only watches the form.

## Values that are not JSON

`String`, `num`, `bool` are saved as they are. Anything else needs both functions, including a typed list:

```dart
AdvancedFieldController<DateTime?, MyError>(
  jsonKey: 'birthDate',
  initialValue: null,
  toJson: (date) => date?.toIso8601String(),
  fromJson: (json) => json == null ? null : DateTime.parse(json as String),
);
// List<String>: fromJson: (json) => List<String>.from(json! as List)
```

A field class of your own overrides `Object? toJson()` and `void restore(Object? json)` instead; `restore` ends in `prefill` and must forward `super.jsonKey` in its constructor. `restore` and `fromJson` may run more than once, so no side effects.

Selects take only `toJson: (option) => option.id`; an enum is saved by name without it. `restore` looks the saved option up in `options`. While `options` is empty the choice waits for the first `setOptions` that brings a list, and stays in `toJson()` meanwhile. If a relation resets another field when that choice is selected, keep the values around the call: `final before = form.toJson(); field.setOptions(list); form.restore(before);`.

## A list of subforms

Members have no fixed keys and do not exist when a draft is read. The form that owns the list adds them without a `jsonKey` and overrides three methods: `toJson()` adds an array of `member.toJson()`, `restore()` grows or shrinks the list to the saved length and restores each member, `resetAll()` removes the members before calling `super`. `restore` must change nothing when called twice with the same JSON.

## After a restore

- No errors or statuses come back; call `validate()` for verdicts.
- Fields without a key are empty, so a user restored onto a late step can fail validation on an early one: on submit, go to the first step whose `value.canSubmit` is false.
- `wasModified` is true when the restored values differ from the initial ones; `resetAll()` goes back to the initial values, not to the draft.

Test a round trip through `jsonEncode` and `jsonDecode`, and expect `form.toJson()` to equal what was restored.
