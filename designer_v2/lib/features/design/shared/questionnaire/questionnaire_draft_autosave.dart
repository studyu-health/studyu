import 'dart:async';

class QuestionnaireDraftAutosave<T extends Object>({
  required Stream<Object?> changes,
  required T? initialSnapshot,
  required final T Function() snapshot,
  required final String Function(T) fingerprint,
  required final Future<void> Function(T) save,
  required final bool Function() canSave,
  required final void Function() prepare,
  final void Function(T)? onSaved,
}) {
  static const debounce = Duration(milliseconds: 400);

  this {
    if (initialSnapshot != null) markSaved(initialSnapshot);
    _subscription = changes.listen((_) {
      if (!canSave()) return;
      _timer?.cancel();
      _timer = Timer(debounce, () => unawaited(flush()));
    });
  }

  late final StreamSubscription<Object?> _subscription;
  Timer? _timer;
  Future<void>? _pending;
  bool _saveAgain = false;
  bool _disposed = false;
  String? _savedFingerprint;

  bool get isDirty => _savedFingerprint != fingerprint(snapshot());

  bool get isSaving => _pending != null;

  void markSaved(T snapshot) => _savedFingerprint = fingerprint(snapshot);

  bool matchesSaved(T snapshot) => _savedFingerprint == fingerprint(snapshot);

  Future<void> flush() {
    _timer?.cancel();
    if (_disposed || !canSave()) return Future.value();
    if (_pending case final pending?) {
      _saveAgain = true;
      return pending;
    }
    return _pending = Future<void>.microtask(_savePending);
  }

  Future<void> _savePending() async {
    try {
      do {
        _saveAgain = false;
        if (_disposed || !canSave()) return;
        prepare();
        final current = snapshot();
        if (matchesSaved(current)) return;
        try {
          await save(current);
        } on Object {
          // The study controller reports save failures. Keep edits for retry.
          return;
        }
        markSaved(current);
        if (!_disposed) onSaved?.call(current);
      } while (_saveAgain);
    } finally {
      _pending = null;
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_subscription.cancel());
  }
}
