# Server errors, read-only, reset, prefill

```dart
field.setError(MyError.emailTaken); // status follows the code
field.setError(null);               // clears the sync slot
field.clearErrors();                // sync slot, async verdict, and lastFailure
field.markReadOnly();               // setValue is a no-op; validate() still runs
field.prefill(value);               // program write
field.reset();                      // back to initialValue; clears both errors,
                                    // the async verdict, and lastFailure; untouched
                                    // again. Works while read-only. Keeps readOnly
                                    // and validationMode — those are configuration.
form.assignServerErrors(errors);    // a whole response: each field claims its own, the rest is returned
form.markReadOnly();
form.clearErrors();
form.resetAll();
form.setValidationEnabled(false);   // this subtree stops validating and stops counting
```

Push server errors **after** the `await`. `validate()`, and anything else that re-runs the sync validator, overwrites a pushed code — which is also why a rejection clears itself on the next submit or edit. `setError` writes the sync slot only. A code an async round recorded survives it; `clearErrors()` wipes both.

`hasFailedValidation` clears on `setValue`, `prefill`, `clearErrors()`, `reset()`, `setError(null)`, or the next `validate()`. `markReadOnly()` keeps `failedValidation` (and drops `lastFailure`) so a frozen field still blocks submit.

## Errors that carry text

An enum cannot hold a message the server wrote. `E` only has to be non-nullable, so a sealed class works:

```dart
sealed class SignupError {}

class RequiredError implements SignupError {}

class ServerMessage implements SignupError {
  ServerMessage(this.message);
  final String message;
}

String translate(SignupError error) => switch (error) {
  RequiredError() => 'This field is required',
  ServerMessage(:final message) => message,
};
```

## A whole response at once

When a submit fails and the server returns a list of errors, do not loop over the fields or write a `switch` over codes where the form is submitted. Each field says which errors are its own with `mapServerErrors:`, and `form.assignServerErrors(errors)` sets them. It returns the errors no field claims; the analyzer warns when that result is dropped.

```dart
// Written once per backend. The errors are Objects: pass a class of your own
// and pick it out with whereType.
final class FieldError {
  const FieldError(this.path, this.message);

  final String path;
  final String message;
}

SignupError? Function(List<Object>) at(String path) => (errors) => errors
    .whereType<FieldError>()
    .where((error) => error.path == path)
    .map((error) => ServerMessage(error.message))
    .firstOrNull;

final email = AdvancedTextFieldController<SignupError>(
  validator: filled(RequiredError()),
  mapServerErrors: at('email'),
);

// After validate() and after the await:
final rest = form.assignServerErrors(response.errors);
if (rest.isNotEmpty) showFormError(rest.first.message);
```

- For error codes, keep the code on the error enum and write `claims([MyError.a, MyError.b])` the same way.
- It reaches every field that `validate()` covers, subforms included. A detached subform, or one with validation off, claims nothing and its errors are returned in `rest`.
- Nothing is cleared: a field that claims no error keeps its state. `validate()` at the start of the next submit is what clears.
- The function is asked about each error alone (a list of one): an error it answers to is the field's own and is not returned. Then it is asked about all of the field's errors together, and the field shows what it returns. To show all of them, make the field's error a list; an empty list means the same as `null`.
- Several fields may claim the same error.
- With dot shorthands in the function, write the error type on the controller (`AdvancedTextFieldController<SignupError>`).
- For one or two server errors, `field.setError(...)` is shorter.

## Prefilling an edit form

`prefill(value)` stores the value, clears both errors, validates nothing, and leaves the field untouched. It takes what the field holds: `V?` on a single select (`null` clears), a `Set<V>` on a multi-select.

`wasModified` is baselined at `registerFields`. A controller that registers and *then* prefills from a fetch reports `wasModified: true` forever. Either construct the fields with the loaded data as `initialValue:`, or call `registerFields` again with the **same** list once the data arrives.

Re-registering those same controllers is safe — the form drops its old listeners first and owns each field once — and it re-baselines **this** form only. Each subform keeps its own baseline and needs its own re-registration. `reset()` still returns to the constructor's `initialValue`, so a later `resetAll()` lands off the new baseline and `wasModified` flips back to true. Prefer `initialValue:` when the data exists before construction, or the form has a discard button.
