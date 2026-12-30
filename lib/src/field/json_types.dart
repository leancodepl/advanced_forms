/// Whether [S] is a subtype of [T]. Dart cannot ask this of two type arguments
/// directly, but a list of one is a list of the other exactly then.
bool isSubtype<S, T>() => <S>[] is List<T>;

/// Whether what `jsonDecode` returns can be a value of type [T].
bool comesBackFromJson<T>() =>
    isSubtype<String, T>() ||
    isSubtype<int, T>() ||
    isSubtype<double, T>() ||
    isSubtype<bool, T>() ||
    isSubtype<List<dynamic>, T>() ||
    isSubtype<Map<String, dynamic>, T>();

/// Whether an option of type [V] is JSON as a select saves it without a
/// `toJson`: a text, a number, a boolean, an enum (saved by name), a list or a
/// map. A type as wide as `Object` can only be told by its value, which the
/// form checks when it saves.
bool optionIsJson<V>() =>
    isSubtype<V, String?>() ||
    isSubtype<V, num?>() ||
    isSubtype<V, bool?>() ||
    isSubtype<V, Enum?>() ||
    isSubtype<V, List<Object?>?>() ||
    isSubtype<V, Map<String, Object?>?>() ||
    isSubtype<String, V>();
