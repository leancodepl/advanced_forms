## 0.4.0

Drafts: a new, opt-in API that lets a long form survive an app restart. Mark the fields to save, and the form gives you its values as JSON, puts them back, and can save them after every change.

* **Save and restore in one call each.** `form.valuesToJson()` gives the form as plain JSON and `form.restoreValues(json)` puts it back.
* **Autosave in one line.** `form.autosave(save)` saves after every change. With `debounce:` it waits for a pause in typing, and what is still waiting is saved when the app leaves the foreground.
* **You choose what is saved.** Only fields with a `jsonKey` go into a draft, so a password without one is never saved. Subforms join with `addSubform(form, jsonKey: ...)`.
* **You choose where it is kept.** The package stores nothing itself: keep the JSON in `shared_preferences`, a Hive box, a file or on your server.
* **Old drafts are safe.** `restoreValues` never throws over a draft from an older version of the app, and a restored form shows no errors until you validate it.
* **Any type of value.** A `DateTime` or a class of your own takes a `jsonCodec`, and `FieldCodec(encode: ..., decode: ...)` makes one from two functions. A select of a class takes `toJson: (option) => option.id`, and an enum is saved by its name.
* **Options that load later.** A select whose options come from the server keeps its saved choice until `setOptions` brings the list.
* **Works with Flutter's state restoration.** `RestorableFormValues(form)` keeps a form's values in the restoration data: register it in the `restoreState` of a `State` with `RestorationMixin`.
* **Try it.** The [drafts docs](https://advanced-forms.leancode.co/docs/drafts) have a live demo: type, kill the app and open it again.

Also in this release:

* `resetAll()` now fires `onValuesChanged` when it resets a section that its `enabled:` condition has switched off.

Breaking changes:

* `AdvancedFormController` has new methods `valuesToJson`, `restoreValues` and `autosave`, and `AdvancedFieldController` has `valueToJson` and `restoreValue`. If your own subclass has a method with one of these names, rename it. An override of `valuesToJson` or `restoreValues` on a form must call `super`, and the analyzer warns when it does not.

## 0.3.1

* `resetAll()` now also resets a section that its `enabled:` condition has switched off.
* `addSubform` and `removeSubform` now fire `onValuesChanged`, so a parent's `wasModified` stays correct.
* `addSubform` without `enabled:` now keeps the section attached, even if it was added with `enabled:` before.

## 0.3.0

* You can write your own validation mode: extend `CustomValidationMode`, override `decide`, and set it like a built-in one. A rule sees which event is happening and what happened to the field before, and answers what to run: nothing, the sync validator, or both. An untouched field still validates nothing, and `validate()` still ignores the mode.
* New built-in mode `ValidationMode.afterFirstUnfocus`: quiet while the user types, validates when the field is first left, and from then on validates every edit, so an error disappears the moment the value is fixed.

Breaking changes:

* `ValidationMode` is no longer an enum. The constants `ValidationMode.manual` and the rest still work; `ValidationMode.values` and `.name` are gone, and a `switch` over the modes matches on the classes behind the constants (`ManualValidationMode()` and so on) with `CustomValidationMode()` as the last case.
* Removed the deprecated `AdvancedFieldController.stream` extension, as announced; listen with `addListener`, `subscribeToFields` or the builder widgets, and wrap a listener in a `StreamController` where a pipeline needs a stream.

## 0.2.4

* The skill is renamed to `advanced-forms-build-forms` to match the Agent Skills spec. Run `dart run skills@ get` again to get the new name.
* The skill is split into a short `SKILL.md` and reference files, so it uses fewer tokens.
* The docs recommend `dart run skills@ get` as the way to install the skill.
* The package now works with `equatable` 3.0.0.

## 0.2.3

* Fixed `validate()` returning a stale answer when called again before the first call had finished; every call now re-runs the sync validators and only an async check in flight is shared.
* A section detached by its `enabled:` condition has its errors cleared, so it does not come back red.
* The first `validate()` caller now gets `false` when a later call finds a sync error before the async check lands.
* Concurrent `validate()` calls no longer return the same `Future` instance; they still share one async check.
* `validate()` on a disposed form returns `false` instead of the result still in flight.
* The migration guide covers the untouched-field gate, what throws after `dispose()`, `reset()` keeping `readOnly`, porting field streams and disposing subforms that are gone for good.

## 0.2.2

* Conditional sections in one line: `addSubform(invoice, enabled: () => needsInvoice.fieldValue)` attaches and detaches the section as the checkbox flips, and its values survive.
* Added `setOptions` to both select controllers, so the list of options can change while the form is open.
* The single-select controller now copies the `options` you pass, as the multi-select always did.
* The agent skill is a Dart package skill: `dart run skills@ get` installs it.
* Documented how a prefilled field can react to another field before the user touches it.
* The new logo on the website, the favicon and the README.

## 0.2.1+1

* Documentation only, no library changes.
* The README leads with what the package does for you, labels the three snippets of the first form, and shows screenshots of what they render.
* Fixed the e-mail validator in the examples: it only looked for an `@`, so the sign-up demo on the website accepted addresses with spaces in them.

## 0.2.1

* Added `mustBeTrue` validator for boolean fields: rejects `false` and null.
* Fixed `AdvancedFormState.allFields` throwing when a subform's fields were registered as an explicitly typed list.
* Updated the `advanced_forms` skill with the latest features.
* The README overview diagram is a single dark version with its own background, so it renders the same in light and dark themes.

## 0.2.0+3

* Fix static analysis for latest Flutter versions

## 0.2.0+2

* Updated docs

## 0.2.0

> Upgrading from 0.1.x? See [MIGRATION.md](./MIGRATION.md) for a step-by-step guide.

### Breaking changes

* The package is renamed from `leancode_forms` to `advanced_forms`. Update the dependency name and change every `package:leancode_forms/...` import to `package:advanced_forms/...`.
* Minimum Flutter is now 3.19.0 (was 3.10.0), i.e. Dart 3.3.
* Rebuilt on `ChangeNotifier` / `ValueListenable`, so `flutter_bloc` and `rxdart` are no longer dependencies.
* Renamed the core classes:
  * `FieldCubit` → `AdvancedFieldController`
  * `TextFieldCubit` → `AdvancedTextFieldController`
  * `BooleanFieldCubit` → `AdvancedBooleanFieldController`
  * `SingleSelectFieldCubit` → `AdvancedSingleSelectFieldController`
  * `MultiSelectFieldCubit` → `AdvancedMultiSelectFieldController`
  * `FormGroupCubit` → `AdvancedFormController`
  * `FieldState` → `AdvancedFieldState`
  * `FormGroupState` → `AdvancedFormState`
  * `FieldBuilder` → `AdvancedFieldBuilder`
* Renamed `close()` to `dispose()` on both controllers, and removed the `Disposable` mixin.
* `AdvancedFieldBuilder` wraps `ValueListenableBuilder` instead of `BlocBuilder`, so `builder` is a `ValueWidgetBuilder` and takes a third `child` parameter. `ValueListenableBuilder` works directly too.
* Replaced `asyncValidator` and `asyncValidationDebounce` with `asyncValidation: AsyncValidation(validator:, debounce:, timeout:, onFailure:, failureToError:)`.
* `validate()` returns `Future<bool>` on both controllers and now runs the async validators. **Await it.**
* `autovalidate` is replaced by a named validation mode. `ValidationMode` has three members — `manual` (the default), `onUserInteraction` (what `autovalidate: true` did) and the new `onUnfocus`. Set it on `AdvancedFormController` through the constructor or `setValidationMode`, and it reaches every field and subform in the tree, including ones registered or attached later. `AdvancedFieldState.autovalidate` becomes `AdvancedFieldState.validationMode`, and `setAutovalidate(bool)` becomes `setValidationMode(ValidationMode)` on both controllers.
* `validate()` no longer turns validation on and lost its `enableAutovalidate` parameter on both controllers. The mode you set is the mode the form keeps for its whole life, which is what makes a subform attached after the first submit behave exactly like one attached at build time.
* In every mode, a field the user has never edited validates nothing on its own — not on its own change, not when a field it depends on changes, and not on losing focus. `await form.validate()` still checks those, so a bad prefilled value cannot get through. Use the new `field.prefill(value)` for a value the user did not type: it stores the value and clears the errors without making the field count as edited.
* `form.validateWithAutovalidate()` is renamed to `form.revalidateSync()`, matching the field method it broadcasts.
* `setValidationEnabled(false)` now reaches subforms, and a switched-off subtree stops counting entirely: its fields validate nothing, and they are excluded from `canSubmit`, `validating`, `hasFailedValidation` and `validationErrors` as well as from `validate()`. It composes with a parent's switch by AND, so a section that opted out stays out.
* `reset()` keeps the validation mode and `readOnly`, and makes the field count as untouched again. Previously `form.resetAll()` unlocked fields your code had locked, and undid the autovalidate that `form.validate()` turned on.
* `setError(null)` clears `validationError` and the status follows, instead of leaving the field `invalid` with nothing to show. It leaves `asyncError` alone — use `clearErrors()` for both.
* An error never outlives the value it described: changing the value clears both errors, and so does starting a check.
* `removeSubform` returns `void` — drop the `await`.
* `removeSubform` only detaches: it no longer disposes the subform, and the `close` flag is gone. The parent owns every subform it was given and disposes them all in `dispose()`, skipping any the caller disposed itself.
* A disposed controller throws a `StateError` from `registerFields`, `setValidationEnabled`, `addSubform`, `removeSubform`, `subscribeToFields` and `setValue`.
* `AdvancedMultiSelectFieldController` copies the `initialValue` set and the `options` list, so mutating what you passed in never reaches the field.
* `FieldStatus` has a new `failedValidation` value, for a check that could not run. Exhaustive `switch`es need an arm for it.
* `AdvancedFormState.validationErrors` reports each field's `error` (sync **or** async) instead of `validationError`.
* `select` and `addValue` assert that the value is one of `options`, and so does `toggleElement` when it adds.
* `onValuesChangedStream` / `onStatusChangedStream` are now the `Listenable`s `onValuesChanged` / `onStatusChanged`. `onStatusChanged` carries no payload.
* Removed `clear()` from the text, single-select, and multi-select controllers — call `reset()`.

### Added

* `AsyncValidation.timeout` bounds how long a check may run (default: no bound), and `AsyncValidation.failureToError` turns a failed check into a displayable error code.
* `AdvancedFieldController.lastFailure` carries the exception, its stack trace, and whether the check timed out.
* `AdvancedFormState.canSubmit` and `AdvancedFormState.hasFailedValidation` report submit readiness and failed checks across the whole form.
* The single-select and multi-select controllers accept `asyncValidation`, which they could not before.
* `AdvancedTextFieldController` owns a `TextEditingController` (`field.textController`) kept in two-way sync with the value. Every `AdvancedFieldController` has a `FocusNode` (`field.focusNode`) with a `focus()` shortcut, so a dropdown or a date picker gets one too — not just text fields. Pass `focusNode:` to the constructor to bind a node you already own; the field then never disposes it.
* `AdvancedFieldController` gained an optional `String? name` for debugging, logging, and serialization.
* `AdvancedFieldController.revalidateSync()` re-runs the sync validator when the field validates itself, for custom cross-field wiring.
* `ValidationMode.onUnfocus` validates a field when focus moves away from it. Leaving flushes a debounce in any mode; a value unchanged since its last check reuses that answer, so repeated focus cycles cost no requests, and a check that failed is retried. Bind the field's `focusNode` for it to fire, or call `field.handleUnfocus()` from a widget that manages focus itself, such as a picker.
* `field.handleUnfocus()` returns `Future<void>`, so a caller that wants to can await the validation it starts. Nothing has to: it reports its own failures.
* A field may opt out of its form's mode with `field.setValidationMode(...)`, and a subform with its own mode — from its constructor or its setter — keeps it. A later change of the parent's mode reaches every other child. `validationEnabled` still outranks every mode.

### Changed

* Cross-field checks re-run the **sync** validator only, both through `subscribeToFields` and through `validateAll: true`.
* A settled async answer is reused while it still describes the value, so a second submit press on an unchanged form runs no async validators.

### Fixed

* An async result arriving late no longer overwrites a newer value, nor undoes `reset()`, `clearErrors()`, `setError()` or `setValidationEnabled(false)`.
* A validator that throws before its first `await` no longer leaves the field stuck on `validating` forever.
* `markReadOnly()` stops a running check, and removing a subform mid-check no longer leaves the form stuck reporting `validating`.
* `addSubform` and `removeSubform` recompute `wasModified`, so a removed subform no longer latches the parent as modified.
* Text typed into a read-only text field is reverted immediately.

### Deprecated

* `AdvancedFieldController.stream` replaces the `stream` that `FieldCubit` inherited from `Cubit`. It ships deprecated and is removed in 0.3.0 — use `addListener`, `subscribeToFields`, or the builder widgets.

## 0.1.2

* Bumped `bloc` to `^9.0.0`.

## 0.1.1

* Bumped `rxdart` to `^0.28.0`.

## 0.1.0

* Documented the public API in README.md.

## 0.0.1

* Initial version of the library.
