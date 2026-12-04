import 'package:flutter/foundation.dart';

/// Counts how many times a [Listenable] fires.
int Function() countCalls(Listenable listenable) {
  var count = 0;
  listenable.addListener(() => count++);
  return () => count;
}
