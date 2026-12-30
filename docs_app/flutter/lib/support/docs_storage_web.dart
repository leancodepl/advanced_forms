/*
 * AI-Provenance:
 *   model: Claude Fable 5.2
 *   harness: Claude Code
 */
import 'package:web/web.dart' as web;

// The tab's session storage: it survives a reload of the page, which is the
// restart a reader can cause, and is gone when the tab is closed, so what
// somebody typed into a demo does not stay in their browser. A browser may
// refuse storage altogether (blocked cookies, some private modes); the demo
// then keeps its draft in memory only.

String? readStored(String key) {
  try {
    return web.window.sessionStorage.getItem(key);
  } on Object {
    return null;
  }
}

void writeStored(String key, String? value) {
  try {
    if (value == null) {
      web.window.sessionStorage.removeItem(key);
    } else {
      web.window.sessionStorage.setItem(key, value);
    }
  } on Object {
    // Kept in memory by the caller.
  }
}
