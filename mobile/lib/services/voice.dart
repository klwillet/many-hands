import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Voice-to-text. One shared recognizer; any text field can get a mic button
/// that dictates into its controller.
class Voice {
  static final SpeechToText _stt = SpeechToText();
  static bool _ready = false;
  static final ValueNotifier<TextEditingController?> listeningTo = ValueNotifier(null);

  static Future<bool> _init() async {
    if (_ready) return true;
    _ready = await _stt.initialize(
      onStatus: (s) {
        if (s == 'done' || s == 'notListening') listeningTo.value = null;
      },
      onError: (_) => listeningTo.value = null,
    );
    return _ready;
  }

  /// Starts dictation into [controller]. Words are added after any text already there.
  static Future<String?> start(TextEditingController controller, {VoidCallback? onFinal}) async {
    if (!await _init()) return 'Voice input is not available. Check microphone and speech permissions in Settings.';
    if (_stt.isListening) await _stt.stop();
    final before = controller.text.trim();
    listeningTo.value = controller;
    await _stt.listen(
      listenOptions: SpeechListenOptions(
        partialResults: true,
        listenMode: ListenMode.dictation,
        cancelOnError: true,
        pauseFor: const Duration(seconds: 3),
        listenFor: const Duration(seconds: 60),
      ),
      onResult: (r) {
        final spoken = r.recognizedWords;
        final text = before.isEmpty ? spoken : '$before $spoken';
        controller.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        if (r.finalResult) {
          listeningTo.value = null;
          onFinal?.call();
        }
      },
    );
    return null;
  }

  static Future<void> stop() async {
    await _stt.stop();
    listeningTo.value = null;
  }
}

/// A mic icon button for a text field's suffix. Tap to dictate, tap again to stop.
class MicButton extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback? onFinal;
  const MicButton({super.key, required this.controller, this.onFinal});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingController?>(
      valueListenable: Voice.listeningTo,
      builder: (context, active, _) {
        final on = active == controller;
        return IconButton(
          tooltip: on ? 'Stop dictation' : 'Speak instead of typing',
          icon: Icon(on ? Icons.mic : Icons.mic_none, color: on ? Colors.red.shade600 : null),
          onPressed: () async {
            if (on) return Voice.stop();
            final err = await Voice.start(controller, onFinal: onFinal);
            if (err != null && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
            }
          },
        );
      },
    );
  }
}
