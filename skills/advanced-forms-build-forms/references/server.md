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
form.assignServerErrors(errors);    // a whole response: each field takes its own, the rest comes back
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

When the server answers a submit with a list of errors, do not loop over the fields or write a `switch` over codes where the form is submitted. Each field says which errors are its own with `serverError:`, and `form.assignServerErrors(errors)` hands the list out. It returns the errors no field shows; the analyzer warns when that result is dropped.

```dart
// Written once per backend. The parameter is an Object: match on your own type.
SignupError? Function(Object) at(String path) => (error) => switch (error) {
  MapEntry(key: final String key, value: final String message) when key == path =>
    ServerMessage(message),
  _ => null,
};

final email = AdvancedTextFieldController<SignupError>(
  validator: filled(RequiredError()),
  serverError: at('email'),
);

// After validate() and after the await:
final rest = form.assignServerErrors(response.errors.entries);
if (rest.isNotEmpty) showFormError(rest.first.value);
```

- For error codes, keep the code on the error enum and write `claims([MyError.a, MyError.b])` the same way.
- It reaches every field that counts, subforms included. A detached subform, or one with validation off, takes nothing and its errors come back in `rest`.
- Nothing is cleared: a field that takes no error keeps its state. `validate()` at the start of the next submit is what clears.
- A field shows one error: the first it answers to. The others come back in `rest`.
- A custom field controller class must forward `super.serverError`.
- With dot shorthands in the function, write the error type on the controller (`AdvancedTextFieldController<SignupError>`).
- For one or two server errors, `field.setError(...)` is shorter.

## Prefilling an edit form

`prefill(value)` stores the value, clears both errors, validates nothing, and leaves the field untouched. It takes what the field holds: `V?` on a single select (`null` clears), a `Set<V>` on a multi-select.

`wasModified` is baselined at `registerFields`. A controller that registers and *then* prefills from a fetch reports `wasModified: true` forever. Either construct the fields with the loaded data as `initialValue:`, or call `registerFields` again with the **same** list once the data arrives.

Re-registering those same controllers is safe — the form drops its old listeners first and owns each field once — and it re-baselines **this** form only. Each subform keeps its own baseline and needs its own re-registration. `reset()` still returns to the constructor's `initialValue`, so a later `resetAll()` lands off the new baseline and `wasModified` flips back to true. Prefer `initialValue:` when the data exists before construction, or the form has a discard button.
