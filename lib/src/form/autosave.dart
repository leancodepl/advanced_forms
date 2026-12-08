part of 'advanced_form_controller.dart';

// One running autosave(): the listener on the values, the write that waits out
// the debounce, and the watch on the app going to the background.
class _Autosave with WidgetsBindingObserver {
  _Autosave(this._form, this._save, this._debounce) {
    _form.onValuesChanged.addListener(_onValuesChanged);
  }

  final AdvancedFormController _form;
  final void Function(Map<String, Object?> json) _save;
  final Duration _debounce;
  Timer? _timer;
  WidgetsBinding? _observed;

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
      _write();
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
    if (_timer == null) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    _write();
  }

  // Reported, not thrown: the caller is a field's listener, a timer or
  // dispose(), and none of them can do anything about a failed write.
  void _write() {
    try {
      _save(_form.toJson());
    } catch (err, st) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: err,
          stack: st,
          library: 'advanced_forms',
          context: ErrorDescription('autosaving a form'),
        ),
      );
    }
  }

  /// Stops saving. A write that was waiting is dropped.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _form.onValuesChanged.removeListener(_onValuesChanged);
    _observed?.removeObserver(this);
    _observed = null;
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
