import 'dart:convert';

/// A field's `jsonCodec` made of two functions: [encode] turns the value into
/// JSON, and [decode] turns that JSON back into a value.
///
/// ```dart
/// final dateCodec = FieldCodec<DateTime?>(
///   encode: (date) => date?.toIso8601String(),
///   decode: (json) => json == null ? null : DateTime.parse(json as String),
/// );
///
/// final birthDate = AdvancedFieldController<DateTime?, MyError>(
///   jsonKey: 'birthDate',
///   initialValue: null,
///   jsonCodec: dateCodec,
/// );
/// ```
///
/// [decode] gets the JSON as `jsonDecode` gives it: a map is a
/// `Map<String, dynamic>` and a list a `List<dynamic>`. When it cannot read
/// what it gets, it can throw: the form's `restoreValues` catches it, and the
/// field keeps what it has.
///
/// Make one codec for a type and give it to every field that holds it. A class
/// of your own that extends [Codec] works as well.
class FieldCodec<T> extends Codec<T, Object?> {
  /// Creates a codec from [encode] and [decode].
  const FieldCodec({
    required Object? Function(T value) encode,
    required T Function(Object? json) decode,
  })  : _encode = encode,
        _decode = decode;

  final Object? Function(T value) _encode;
  final T Function(Object? json) _decode;

  @override
  Converter<T, Object?> get encoder => _FunctionConverter(_encode);

  @override
  Converter<Object?, T> get decoder => _FunctionConverter(_decode);
}

class _FunctionConverter<S, T> extends Converter<S, T> {
  const _FunctionConverter(this._convert);

  final T Function(S input) _convert;

  @override
  T convert(S input) => _convert(input);
}
