import 'dart:async';

/// Se activa cuando una condición se mantiene sin interrupción un tiempo.
class Hold {
  Hold(this.duration, this.onReached);
  final Duration duration;
  final void Function() onReached;
  Timer? _timer;
  bool _reached = false;

  bool get reached => _reached;

  void update(bool ok) {
    if (!ok) return cancel();
    if (_reached || _timer != null) return;
    _timer = Timer(duration, () {
      _timer = null;
      _reached = true;
      onReached();
    });
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _reached = false;
  }
}
