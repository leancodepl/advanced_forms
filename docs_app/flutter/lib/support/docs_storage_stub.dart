/*
 * AI-Provenance:
 *   model: Claude Fable 5.2
 *   harness: Claude Code
 */

/// Where no browser is around (the VM tests), nothing outlives the process.
String? readStored(String key) => null;

void writeStored(String key, String? value) {}
