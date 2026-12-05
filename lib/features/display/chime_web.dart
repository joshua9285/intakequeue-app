import 'dart:js_interop';

// The browser's Web Audio API: two soft tones, high then low ("ding-dong").

@JS('AudioContext')
extension type _AudioContext._(JSObject _) implements JSObject {
  external factory _AudioContext();
  external double get currentTime;
  external JSObject get destination;
  external _Oscillator createOscillator();
  external _Gain createGain();
  external JSPromise<JSAny?> resume();
}

extension type _AudioParam._(JSObject _) implements JSObject {
  external void setValueAtTime(double value, double time);
  external void exponentialRampToValueAtTime(double value, double time);
}

extension type _Oscillator._(JSObject _) implements JSObject {
  external _AudioParam get frequency;
  external set type(String value);
  external void connect(JSObject node);
  external void start(double when);
  external void stop(double when);
}

extension type _Gain._(JSObject _) implements JSObject {
  external _AudioParam get gain;
  external void connect(JSObject node);
}

const chimeSupported = true;

_AudioContext? _context;

/// Creates the audio context. Browsers allow this only from a tap, so it runs from the sound button.
bool unlockChime() {
  try {
    _context ??= _AudioContext();
    _context!.resume();
    return true;
  } catch (_) {
    return false;
  }
}

void playChime() {
  final context = _context;
  if (context == null) return;
  try {
    final start = context.currentTime;
    void tone(double frequency, double at) {
      final oscillator = context.createOscillator()..type = 'sine';
      final gain = context.createGain();
      oscillator.frequency.setValueAtTime(frequency, start + at);
      gain.gain.setValueAtTime(0.0001, start + at);
      gain.gain.exponentialRampToValueAtTime(0.3, start + at + 0.03);
      gain.gain.exponentialRampToValueAtTime(0.0001, start + at + 0.9);
      oscillator.connect(gain);
      gain.connect(context.destination);
      oscillator.start(start + at);
      oscillator.stop(start + at + 1.0);
    }

    tone(880, 0);
    tone(660, 0.45);
  } catch (_) {
    // No sound is better than a broken display.
  }
}
