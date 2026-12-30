/*
 * AI-Provenance:
 *   model: Claude Fable 5.2
 *   harness: Claude Code
 */
import 'dart:async';
import 'dart:convert';

import 'package:advanced_forms_docs_islands/support/docs_storage_stub.dart'
    if (dart.library.js_interop) 'package:advanced_forms_docs_islands/support/docs_storage_web.dart';
import 'package:flutter/material.dart';

/// A place for an example to keep a string, standing in for whatever an app
/// would use: `shared_preferences`, a file, a database.
///
/// The package stores nothing, so an example about drafts needs somewhere to
/// put one. This keeps it for as long as the browser tab lives, so the draft
/// is still there after the reader reloads the page, and the same instance is
/// handed to every example, so it is still there after an example "restarts"
/// by building its form again.
class DocsStorage extends ChangeNotifier {
  DocsStorage._();

  /// The storage every example shares, as an app shares its preferences.
  static final instance = DocsStorage._();

  static const _prefix = 'advanced-forms-docs:';

  // What has been read or written so far, so the browser is asked once per
  // key. A browser that refuses storage leaves this as all there is.
  final _cache = <String, String?>{};

  String? getString(String key) =>
      _cache.putIfAbsent(key, () => readStored('$_prefix$key'));

  void setString(String key, String value) => _write(key, value);

  void remove(String key) => _write(key, null);

  void _write(String key, String? value) {
    if (getString(key) == value) {
      return;
    }
    _cache[key] = value;
    writeStored('$_prefix$key', value);
    // Later, not now: a form writes a waiting draft while it is disposed, and
    // a view listening here must not be told to rebuild in the middle of that.
    if (!_notifying) {
      _notifying = true;
      scheduleMicrotask(() {
        _notifying = false;
        notifyListeners();
      });
    }
  }

  var _notifying = false;
}

/// Shows what [storage] holds under [storageKey], as indented JSON, and keeps
/// up with every write: the reader watches the draft change as they type.
class DocsStorageView extends StatelessWidget {
  const DocsStorageView({
    super.key,
    required this.storage,
    required this.storageKey,
  });

  final DocsStorage storage;
  final String storageKey;

  static const _indented = JsonEncoder.withIndent('  ');

  String _pretty(String stored) {
    try {
      return _indented.convert(jsonDecode(stored));
    } on FormatException {
      return stored;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: storage,
      builder: (context, _) {
        final stored = storage.getString(storageKey);
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'IN STORAGE · $storageKey',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                stored == null ? 'nothing yet' : _pretty(stored),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: stored == null ? scheme.onSurfaceVariant : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
