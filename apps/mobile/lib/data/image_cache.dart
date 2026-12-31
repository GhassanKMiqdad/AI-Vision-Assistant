import 'dart:collection';
import 'dart:typed_data';

/// Encoded image bytes kept in memory, bounded by **bytes** (not entries) and
/// evicted least-recently-used first (R08).
///
/// One instance belongs to one signed-in identity: the repository that owns
/// it is rebuilt — and this cache [clear]ed — when the account changes or
/// signs out, so one account's images can never be served to another.
class ByteLruCache {
  ByteLruCache({required this.maxBytes, this.maxEntryBytes});

  /// Total budget for all entries.
  final int maxBytes;

  /// Entries larger than this are not cached at all (defaults to half the
  /// budget, so one huge preview cannot flush everything else).
  final int? maxEntryBytes;

  final LinkedHashMap<String, Uint8List> _entries = LinkedHashMap();
  int _bytes = 0;
  bool _closed = false;

  /// Bytes currently held.
  int get bytes => _bytes;
  int get length => _entries.length;
  Iterable<String> get keys => _entries.keys;
  bool get isClosed => _closed;

  Uint8List? get(String key) {
    final hit = _entries.remove(key);
    if (hit != null) _entries[key] = hit; // most recently used goes last
    return hit;
  }

  bool contains(String key) => _entries.containsKey(key);

  void put(String key, Uint8List value) {
    // A late response for a signed-out identity must not repopulate us.
    if (_closed) return;
    final limit = maxEntryBytes ?? maxBytes ~/ 2;
    remove(key);
    if (value.lengthInBytes > limit) return;
    _entries[key] = value;
    _bytes += value.lengthInBytes;
    while (_bytes > maxBytes && _entries.isNotEmpty) {
      final oldest = _entries.keys.first;
      _bytes -= _entries.remove(oldest)!.lengthInBytes;
    }
  }

  void remove(String key) {
    final old = _entries.remove(key);
    if (old != null) _bytes -= old.lengthInBytes;
  }

  /// Removes every entry whose key starts with [prefix] (e.g. one session).
  void removeWhere(bool Function(String key) test) {
    for (final k in _entries.keys.where(test).toList()) {
      remove(k);
    }
  }

  void clear() {
    _entries.clear();
    _bytes = 0;
  }

  /// Clears and refuses further writes (identity ended).
  void close() {
    clear();
    _closed = true;
  }
}
