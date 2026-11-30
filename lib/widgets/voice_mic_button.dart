import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../app.dart';
import 'common.dart';

/// WhatsApp-style hold-to-talk mic button.
/// Press & hold -> speak Urdu -> release. The recognised text is written into
/// [controller], so the existing emotion-detection flow stays exactly the same.
class VoiceMicButton extends StatefulWidget {
  final TextEditingController controller;
  final int maxLength;
  const VoiceMicButton({super.key, required this.controller, this.maxLength = 280});

  @override
  State<VoiceMicButton> createState() => _VoiceMicButtonState();
}

class _VoiceMicButtonState extends State<VoiceMicButton> with SingleTickerProviderStateMixin {
  final SpeechToText _stt = SpeechToText();
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
  Timer? _ticker;
  bool _ready = false, _listening = false, _holding = false;
  String _localeId = 'ur_PK';
  String _base = '', _last = '';
  int _secs = 0;
  DateTime _pressedAt = DateTime.now();

  void _msg(String en, String ur) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(tr(en, ur))));
  }

  Future<bool> _ensureReady() async {
    if (_ready) return true;
    try {
      _ready = await _stt.initialize(onStatus: _onStatus, onError: _onError);
    } catch (_) {
      _ready = false;
    }
    if (!_ready) {
      _msg('Microphone permission is needed for voice input.', 'آواز کے لیے مائیکروفون کی اجازت درکار ہے۔');
      return false;
    }
    try {
      final locales = await _stt.locales();
      final ur = locales.where((l) => l.localeId.toLowerCase().startsWith('ur')).toList();
      if (ur.isNotEmpty) {
        _localeId = ur.firstWhere((l) => l.localeId.toLowerCase().contains('pk'), orElse: () => ur.first).localeId;
      }
    } catch (_) {}
    return true;
  }

  Future<void> _start() async {
    _holding = true;
    _pressedAt = DateTime.now();
    if (!await _ensureReady() || !_holding || !mounted) return;
    // New recording: clear the previous text and start fresh.
    _base = '';
    _last = '';
    widget.controller.clear();
    HapticFeedback.lightImpact();
    setState(() {
      _listening = true;
      _secs = 0;
    });
    _pulse.repeat(reverse: true);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _secs++);
    });
    try {
      await _stt.listen(
        onResult: _onResult,
        localeId: _localeId,
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(seconds: 8),
        listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: true, listenMode: ListenMode.dictation),
      );
    } catch (_) {
      _finish();
      _msg('Could not start recording.', 'ریکارڈنگ شروع نہیں ہو سکی۔');
    }
  }

  Future<void> _stop() async {
    final wasHolding = _holding;
    _holding = false;
    if (!wasHolding) return;
    if (DateTime.now().difference(_pressedAt).inMilliseconds < 600) {
      _msg('Press and hold the mic, speak, then release.', 'مائیک کو دبائے رکھیں، بولیں، پھر چھوڑ دیں۔');
    }
    if (_stt.isListening) await _stt.stop();
    HapticFeedback.selectionClick();
    _finish();
  }

  void _onResult(SpeechRecognitionResult r) {
    final spoken = r.recognizedWords.trim();
    if (spoken.isEmpty) return;
    _last = spoken;
    var t = _base.isEmpty ? spoken : '$_base $spoken';
    if (t.length > widget.maxLength) t = t.substring(0, widget.maxLength);
    widget.controller.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }

  void _onStatus(String s) {
    if (s == 'done' || s == 'notListening') _finish();
  }

  void _onError(SpeechRecognitionError e) {
    final code = e.errorMsg;
    _finish();
    if (code.contains('no_match') || code.contains('speech_timeout')) {
      _msg('Could not hear anything. Please try again.', 'کچھ سنائی نہیں دیا، دوبارہ کوشش کریں۔');
    } else if (code.contains('permission')) {
      _msg('Microphone permission denied. Enable it in settings.', 'مائیکروفون کی اجازت نہیں ملی، سیٹنگز میں فعال کریں۔');
    } else if (code.contains('language')) {
      _msg('Urdu speech recognition is not available on this device.', 'اس ڈیوائس پر اردو وائس ریکگنیشن دستیاب نہیں۔');
    } else {
      _msg('Voice input error. Please try again.', 'وائس اِن پُٹ میں مسئلہ آیا، دوبارہ کوشش کریں۔');
    }
  }

  void _finish() {
    // Make sure everything spoken so far stays in the text box after release.
    if (_last.isNotEmpty) {
      var t = _last;
      if (t.length > widget.maxLength) t = t.substring(0, widget.maxLength);
      if (widget.controller.text != t) {
        widget.controller.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
      }
    }
    _ticker?.cancel();
    _ticker = null;
    _pulse.stop();
    _pulse.value = 0;
    if (mounted && _listening) setState(() => _listening = false);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pulse.dispose();
    _stt.cancel();
    super.dispose();
  }

  String get _time => '${(_secs ~/ 60).toString().padLeft(1, '0')}:${(_secs % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (_listening) ...[
        FadeTransition(opacity: Tween(begin: .3, end: 1.0).animate(_pulse), child: const Icon(Icons.circle, color: Colors.red, size: 10)),
        const SizedBox(width: 6),
        Text(_time, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(width: 6),
        Text(tr('Release to stop', 'چھوڑ دیں'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
        const SizedBox(width: 10),
      ],
      Listener(
        onPointerDown: (_) => _start(),
        onPointerUp: (_) => _stop(),
        onPointerCancel: (_) => _stop(),
        child: Semantics(
          button: true,
          label: 'Hold to record Urdu voice',
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (_, child) => Transform.scale(scale: _listening ? 1.0 + .18 * _pulse.value : 1.0, child: child),
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: _listening ? null : kGradient,
                color: _listening ? Colors.red : null,
                boxShadow: [BoxShadow(color: (_listening ? Colors.red : kPurple).withValues(alpha: .4), blurRadius: _listening ? 22 : 12, offset: const Offset(0, 4))],
              ),
              child: const Icon(Icons.mic, color: Colors.white, size: 24),
            ),
          ),
        ),
      ),
    ]);
  }
}