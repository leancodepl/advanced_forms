part of 'advanced_form_controller.dart';

// One running autosave(): the listener on the values, the write that waits out
// the debounce, the write that is in progress, and the watch on the app going
// to the background.
class _Autosave with WidgetsBindingObserver {
  _Autosave(this._form, this._save, this._debounce) {
    _form.onValuesChanged.addListener(_onValuesChanged);
    try {
      _handed = _form.valuesToJson();
      // Reported by autosave() itself, which reads the values first.
    } catch (_) {}
  }

  final AdvancedFormController _form;
  // FutureOr rather than the Future<void>? the lint asks for, which a
  // function declared void, such as a tear-off of List.add, does not fit.
  // ignore: avoid_futureor_void
  final FutureOr<void> Function(Map<String, Object?> json) _save;
  final Duration _debounce;
  Timer? _timer;
  // With no debounce: a write that waits for the change in progress to end.
  var _queued = false;
  WidgetsBinding? _observed;
  // An async save that has not finished, and the newest values, which wait
  // for it: two writes of one file or one draft never run at once.
  Future<void>? _writing;
  Map<String, Object?>? _next;
  // The JSON handed to save last, and before the first write the JSON the
  // form had when this started: a change that leaves it as it is, such as one
  // of a field without a jsonKey, is nothing to write. Null once a write has
  // failed, since what is stored is then unknown.
  Map<String, Object?>? _handed;

  // Null where there is no app to go to the background: a unit test that
  // never started the binding, or a form made before runApp.
  static WidgetsBinding? get _binding {
    try {
      return WidgetsBinding.instance;
      // The getter has no nullable twin, and what it throws without a binding
      // differs between debug and release.
    } catch (_) {
      return null;
    }
  }

  void _onValuesChanged() {
    if (_debounce == Duration.zero) {
      // Not now: listeners that come after this one, such as a relation, may
      // still change a value in answer, one a section that is off included,
      // which no notification would bring here. A microtask runs after all
      // of them, and after every other change made together, as in
      // resetAll() or restoreValues(), but before anything else can happen.
      if (!_queued) {
        _queued = true;
        scheduleMicrotask(flush);
      }
      return;
    }
    // Watched from the first waiting write on, not from the constructor: the
    // binding may not have existed then.
    _observed ??= _binding?..addObserver(this);
    _timer?.cancel();
    _timer = Timer(_debounce, flush);
  }

  /// Writes now if a write is waiting.
  void flush() {
    if (_timer == null && !_queued) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    _queued = false;
    _write();
  }

  // The values are read now, even if they wait for a write in progress: by
  // the time it ends, the form may be disposed.
  void _write() {
    final Map<String, Object?> json;
    try {
      json = _form.valuesToJson();
    } catch (err, st) {
      _report(err, st);
      return;
    }
    if (const DeepCollectionEquality().equals(json, _next ?? _handed)) {
      return;
    }
    if (_writing != null) {
      _next = json;
      return;
    }
    _send(json);
  }

  void _send(Map<String, Object?> json) {
    if (_call(json) case final written?) {
      _writing = _finish(written);
    }
  }

  // The future of an async save, or null once a sync one has returned.
  Future<void>? _call(Map<String, Object?> json) {
    final Object? written;
    _handed = json;
    try {
      written = _save(json);
    } catch (err, st) {
      _handed = null;
      _report(err, st);
      return null;
    }
    return written is Future<void> ? written : null;
  }

  // Ends with the last write in the chain: the one in progress, then the
  // newest values that waited for it, as long as there are any.
  Future<void> _finish(Future<void> written) async {
    Future<void>? current = written;
    while (current != null) {
      try {
        await current;
      } catch (err, st) {
        _handed = null;
        _report(err, st);
      }
      final next = _next;
      _next = null;
      current = next == null ? null : _call(next);
    }
    _writing = null;
  }

  /// Completes when no write is in progress.
  Future<void> get idle => _writing ?? Future<void>.value();

  // Reported, not thrown: the caller is a field's listener, a timer,
  // dispose() or an async write, and none of them can do anything about a
  // failed write.
  void _report(Object err, StackTrace st) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: err,
        stack: st,
        library: 'advanced_forms',
        context: ErrorDescription('autosaving a form'),
      ),
    );
  }

  /// Stops listening. Values that wait for a write in progress are still
  /// written after it: the form is being disposed, and they are its last.
  void detach() {
    _timer?.cancel();
    _timer = null;
    _queued = false;
    _form.onValuesChanged.removeListener(_onValuesChanged);
    _observed?.removeObserver(this);
    _observed = null;
  }

  /// Stops saving. A write that was waiting is dropped; one in progress
  /// cannot be, and the returned future completes when it has ended.
  Future<void> stop() {
    detach();
    _next = null;
    return idle;
  }

  // The system may kill a backgrounded app without another word, so this is
  // the last moment a waiting write can still land.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      flush();
    }
  }
}
