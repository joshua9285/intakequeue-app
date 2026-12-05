import 'package:material_ui/material_ui.dart';

import '../../core/i18n/language.dart';
import 'chime_stub.dart' if (dart.library.js_interop) 'chime_web.dart' as platform;

/// A short two-tone chime when a new number is called, so people who are not looking at the TV hear it.
/// Owner: Jane Arianne A. Gaela.
///
/// Browsers do not play sound until someone taps the page, so the sound is off until whoever sets up the TV
/// taps "Turn on sound" once. The tone is made in the browser; there is no sound file to download.
class DisplayChime {
  DisplayChime._();

  static final DisplayChime instance = DisplayChime._();

  /// True once the sound is on. Buttons listen to it.
  final ValueNotifier<bool> on = ValueNotifier(false);

  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  /// False outside a browser (tests): the sound button is then not shown.
  bool get supported => platform.chimeSupported;

  /// Turns the sound on (must run from a tap) and plays the chime once, so the person hears it works.
  void turnOn() {
    if (!platform.unlockChime()) return;
    on.value = true;
    platform.playChime();
  }

  void turnOff() => on.value = false;

  /// Plays the chime. Several stations calling at the same moment chime once.
  void play() {
    if (!on.value) return;
    final now = DateTime.now();
    if (now.difference(_last) < const Duration(seconds: 2)) return;
    _last = now;
    platform.playChime();
  }
}

/// "Turn on sound" / "Sound on" for whoever sets up the TV. Quiet, at the edge of the screen.
class ChimeButton extends StatelessWidget {
  const ChimeButton({super.key});

  @override
  Widget build(BuildContext context) {
    final chime = DisplayChime.instance;
    if (!chime.supported) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: chime.on,
      builder: (context, on, _) => TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant),
        onPressed: on ? chime.turnOff : chime.turnOn,
        icon: Icon(on ? Icons.volume_up_outlined : Icons.volume_off_outlined),
        label: Text(context.tr(on ? 'Sound on' : 'Turn on sound')),
      ),
    );
  }
}
