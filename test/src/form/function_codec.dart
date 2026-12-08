import 'dart:convert';

/// A codec made of two functions, to keep the tests short.
class FunctionCodec<T> extends Codec<T, Object?> {
  const FunctionCodec({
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
