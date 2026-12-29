# Saving a draft

Saving a form and reading it back is one call each way: `form.valuesToJson()` gives the values as plain JSON, `form.restoreValues(json)` puts them back. Use it whenever the values of a form should outlive the screen: a draft that is still there after the app is killed, a long form finished later, values kept on a server. Only values travel. Errors, statuses and whether a field was touched do not: a restored form is a prefilled form.

The package stores nothing. Where the JSON is kept: [where to keep it](#where-to-keep-it).

**A stored draft, or Flutter's state restoration?** When what the user typed should still be there after the app was killed, closed or restarted, use a stored draft: `autosave` into the project's storage. State restoration alone is dropped when the user closes the app and needs set-up in the app and its routes, so add it only where the project already uses restoration, or when asked for it.

```dart
final email = AdvancedTextFieldController<MyError>(jsonKey: 'email');
final password = AdvancedTextFieldController<MyError>(); // no jsonKey: never saved
addSubform(address, jsonKey: 'address');

form.restoreValues(readDraft());                 // prefill; never throws over old or broken data
final stop = form.autosave(writeDraft);          // after restoreValues, or reading writes it back
form.autosave(writeDraft, debounce: const Duration(milliseconds: 300));
```

- **What is saved:** fields with a `jsonKey`, and subforms added with one, as nested maps. `name` plays no part. Keys are unique within one form; `valuesToJson()` throws on a duplicate. A section that its `enabled:` condition has switched off is not saved; the form keeps its values and saves them again once it is back on. One taken out with `removeSubform` is not saved either, but keeps its key, so a plain `addSubform` saves it again (swapping one section for another).
- **`restoreValues(json)`** takes whatever `jsonDecode` returned, or the same data from another source (a `RestorationBucket` gives maps as `Map<Object?, Object?>`), and hands it to fields and codecs as `jsonDecode` would have. It writes with `prefill`: no validation, no errors, fields stay untouched, read-only fields are skipped. Unknown keys, missing keys, wrong types and a codec that throws are skipped; an option no longer in `options` is dropped from the choice (a single select ends empty, a multi-select keeps the rest; never the initial value); in a debug build the throw goes to `FlutterError.reportError`, so a `testWidgets` test that causes one on purpose calls `tester.takeException()`. It returns nothing: to learn whether a draft came back whole, compare `form.valuesToJson()` with it. Wrap only `jsonDecode` itself in a `try` for `FormatException`.
- **`autosave(save)`** calls `save(form.valuesToJson())` when a value changes or a subform is added or removed; a change that leaves the JSON as it was, such as one of a field without a `jsonKey`, is not written. The write comes in a microtask, after every listener of the change, relations included; changes made together (`resetAll()`, `restoreValues()`) are written once, and a test reads the write after an `await`. With a `debounce` (a `Duration`, zero by default), a waiting write is made at once when the app leaves the foreground (any lifecycle state but `resumed`); any waiting write is made on `dispose()`. `save` may be async (a file, a request) and must then return its `Future`, or neither the next write nor the stop function waits for it: writes then run one at a time, the newest values last, and what it throws, at once or later, goes to `FlutterError.reportError`; a write that failed is not retried, the next change writes again. The returned function stops it, drops a waiting write, and returns a `Future` that completes when a write in progress has ended.
- **Deleting the draft:** only after a submit that went through (one that failed keeps the draft and the autosave). Call the stop function first and await it, then delete; calling it after `dispose()` is safe. Otherwise the waiting write, the one in progress, or the one on `dispose()` puts it back. For "start over": stop, `form.resetAll()`, start `autosave` again, await the first stop, then delete.
- **Flutter's state restoration** (the screen back after the system killed the app in the background; dropped when the user closes the app): `late final values = RestorableFormValues(form);`, `registerForRestoration(values, 'form')` in `restoreState`, `values.dispose()` in `dispose`. It keeps what `valuesToJson()` gives after every change, with no debounce; the data reaches the engine at the end of the next frame, or at once when no frame is coming. Never a `RestorableChangeNotifier` over the form: the form notifies its listeners on state changes, not on every value. The app needs `restorationScopeId` and `Navigator.restorablePush` with a top-level route builder marked `@pragma('vm:entry-point')`.
- **State outside the form** (a wizard step): save it next to the form's JSON, `{'step': step, 'form': json}`, and write when it changes; `autosave` only watches the form. Read the two parts separately, so a draft without a step still fills the form, and after `restoreValues` take the step only if the wizard has it (a draft from another version may not): otherwise start at the first. The stop function does not stop that write: keep the function in a nullable field, set it to null when calling it, and write the step only while it is set, or a Back after the submit brings the draft back.

## Where to keep it

`autosave` hands over a `Map<String, Object?>` of plain JSON. Pick the storage in this order:

1. **What the project already has.** Read `pubspec.yaml` and the project's data layer first. Any local persistence counts: `shared_preferences`, `hive`, `hive_ce`, `isar`, `drift`, `sqflite`, `sqlite3`, `objectbox`, `sembast`, a secure storage, or a database class or repository of the project's own. Keep the draft in it the way the project already uses it (in a SQL database: a table of key and JSON text, added the way the project adds tables), as a string from `jsonEncode` where the storage wants a string. Never add a second storage next to one that is there.
2. **Nothing yet: suggest Hive.** Say so to the user, then `flutter pub add hive_ce hive_ce_flutter`. `hive_ce` is the maintained continuation of `hive`, which has had no release since 2022. A box takes the map as it is, with nothing to encode, and `restoreValues` reads what the box gives back, a `Map<dynamic, dynamic>`.

```dart
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

await Hive.initFlutter(); // once, before runApp
final drafts = await Hive.openBox<Object?>('drafts');

form.restoreValues(drafts.get('onboarding')); // null when there is no draft
final stop = form.autosave((json) => drafts.put('onboarding', json));

await stop(); // after a submit that went through, then delete
await drafts.delete('onboarding');
```

A draft on a server is the same: `autosave` takes an async function, and the JSON is the request body.

A value that must not sit on the device in plain text, such as a password or a card number, gets no `jsonKey`.

## Values that are not JSON

`String`, `num`, `bool` are saved as they are. Anything else needs a `jsonCodec`, a `Codec<T, Object?>` from `dart:convert`, including a typed list (its decoder returns `List<String>.from(json! as List)`). `FieldCodec` makes one from two functions; make it once per type and share it:

```dart
final dateCodec = FieldCodec<DateTime?>(
  encode: (date) => date?.toIso8601String(),
  decode: (json) => json == null ? null : DateTime.parse(json as String),
);

AdvancedFieldController<DateTime?, MyError>(
  jsonKey: 'birthDate',
  initialValue: null,
  jsonCodec: dateCodec,
);
```

A class that extends `Codec` works as well. `decode` gets JSON as `jsonDecode` gives it (`Map<String, dynamic>`, `List<dynamic>`).

A field class of your own overrides `Object? valueToJson()` and `void restoreValue(Object? json)` instead; `restoreValue` ends in `prefill` and must forward `super.jsonKey` in its constructor. `restoreValue` and the codec may run more than once, so no side effects.

Selects take only `toJson: (option) => option.id`; an enum is saved by name without it, and options of a class must have it, or `valuesToJson()` and `autosave` throw before any option is picked. `restoreValues` looks the saved option up in `options`. A multi-select saves its options in the order of `options`, not the order they were picked in, so a restored form gives back the same JSON. While `options` is empty the choice waits for the first `setOptions` that brings a list, and stays in `valuesToJson()` meanwhile; the field itself holds no value until then, so show it as loading and validate once the list is there. If a relation resets another field when that choice is selected, keep the values around the call: `final before = form.valuesToJson(); field.setOptions(list); form.restoreValues(before);`.

## A list of subforms

Members have no fixed keys and do not exist when a draft is read. The form that owns the list adds them without a `jsonKey` and overrides three methods: `valuesToJson()` adds an array of `member.valuesToJson()`, `restoreValues()` grows or shrinks the list to the saved length and restores each member, `resetAll()` removes the members before calling `super`. `restoreValues` must change nothing when called twice with the same JSON, and reads the draft with patterns (`if (json case {'members': final List<Object?> saved})`), not casts: an older draft may lack the key. A subform whose override throws keeps what it has, the rest is restored, and debug builds report it; an override on the form you call `restoreValues` on throws to you. Both overrides call `super` (`@mustCallSuper`).

## After a restore

- No errors or statuses come back; call `validate()` for verdicts.
- Fields without a key are empty, so a user restored onto a late step can fail validation on an early one: on submit, go to the first step whose `value.canSubmit` is false.
- `wasModified` is true when the restored values differ from the initial ones; `resetAll()` goes back to the initial values, not to the draft.

Test a round trip through `jsonEncode` and `jsonDecode`, and expect `form.valuesToJson()` to equal what was restored.
