import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/core.dart';
import '../models/models.dart';
import '../state/ai_chat_controller.dart';
import '../state/ai_service.dart';
import '../widgets/widgets.dart';

/// AI-тай чатлах дэлгэц: бичих эсвэл дуугаар ярих. Чатын түүх Cloud
/// Firestore-д (`users/{uid}/chat`) хадгалагдаж, хуудас нээгдэхэд сэргэнэ.
class AiChatPage extends StatefulWidget {
  const AiChatPage({this.initialEntry, super.key});

  /// Өгвөл чат нээгдмэгц энэ бүртгэлээс үүссэн эхний мессежийг илгээнэ.
  final MoodEntry? initialEntry;

  @override
  State<AiChatPage> createState() => _AiChatPageState();
}

class _AiChatPageState extends State<AiChatPage> with SingleTickerProviderStateMixin {
  /// Бичлэгийн дээд хугацаа: дараа нь автоматаар зогсоно.
  static const _maxRecording = Duration(seconds: 60);

  AiChatController? _chat;
  final _input = TextEditingController();
  final _scroll = ScrollController();

  // Плагинуудыг зөвхөн хэрэглэхэд үүсгэнэ (тестэд platform channel шаардахгүй).
  AudioRecorder? _recorder;
  AudioPlayer? _player;
  final List<String> _tempFiles = [];

  bool _recording = false;
  bool _loadingHistory = true;
  Timer? _recordTimer;
  int _lastCount = 0;
  bool _lastBusy = false;

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  AiChatController get _c => _chat!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_chat != null) return;
    final app = context.app;
    final chat = AiChatController(
      ai: app.ai,
      voice: app.voice,
      language: app.language,
      context: buildChatContext(
        app.allEntries,
        name: app.user?.firstName,
      ),
      onAudio: _play,
      onMessage: app.saveChatMessage,
      onClear: app.clearChatHistory,
    );
    chat.addListener(_onChanged);
    _chat = chat;
    // Бүртгэлээс нээгдсэн бол эхний мессежийг түүх ачаалагдсаны дараа
    // (AI өмнөх яриаг мэдэж байхаар) зөвхөн нэг удаа илгээнэ.
    final entry = widget.initialEntry;
    final seed = entry == null ? null : buildMoodChatSeed(entry, context.s);
    unawaited(_loadHistory(app.loadChatHistory, seed: seed));
  }

  /// Firestore-оос өмнөх чатыг уншина (интернэтгүй бол Firestore-ийн кэшээс).
  Future<void> _loadHistory(
    Future<List<AiMessage>> Function() load, {
    String? seed,
  }) async {
    List<AiMessage> saved = const [];
    try {
      saved = await load();
    } catch (_) {}
    if (!mounted) return;
    _c.restore(saved);
    setState(() => _loadingHistory = false);
    if (seed != null) unawaited(_c.send(seed));
  }

  Future<void> _confirmClear() async {
    final s = context.s;
    final ok = await confirmDialog(
      context,
      title: s('chat.clearTitle'),
      message: s('chat.clearMessage'),
      confirmLabel: s('common.delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    unawaited(_stopPlayback());
    await _c.clearHistory();
    if (mounted) showSnack(context, s('chat.cleared'));
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _chat?.removeListener(_onChanged);
    _chat?.dispose();
    _pulse.dispose();
    _input.dispose();
    _scroll.dispose();
    final rec = _recorder;
    if (rec != null) {
      unawaited(() async {
        try {
          if (_recording) await rec.cancel();
          await rec.dispose();
        } catch (_) {}
      }());
    }
    final player = _player;
    if (player != null) {
      unawaited(() async {
        try {
          await player.stop();
          await player.dispose();
        } catch (_) {}
      }());
    }
    for (final path in _tempFiles) {
      try {
        File(path).deleteSync();
      } catch (_) {}
    }
    super.dispose();
  }

  void _onChanged() {
    final c = _c;
    final voiceError = c.voiceError;
    if (voiceError != null && mounted) {
      c.clearVoiceError();
      showSnack(context, context.s(voiceError));
    }
    final count = c.history.length;
    final busy = c.busy;
    if (count != _lastCount || busy != _lastBusy || c.error != null) {
      _lastCount = count;
      _lastBusy = busy;
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  // ------------------------------------------------------------ Илгээх

  void _sendText() {
    final text = _input.text;
    if (text.trim().isEmpty || _c.busy || _recording) return;
    _input.clear();
    unawaited(_c.send(text));
  }

  void _sendSuggestion(String text) {
    if (_c.busy || _recording) return;
    unawaited(_stopPlayback());
    unawaited(_c.send(text));
  }

  // ------------------------------------------------------------ Дуу

  Future<void> _play(Uint8List bytes) async {
    if (!mounted || _recording) return;
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}mindful_reply.mp3');
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted || _recording) return;
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.play(DeviceFileSource(file.path));
    } catch (_) {
      // Тоглуулж чадаагүй ч чат үргэлжилнэ.
    }
  }

  Future<void> _stopPlayback() async {
    try {
      await _player?.stop();
    } catch (_) {}
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      await _finishRecording();
      return;
    }
    if (_c.busy) return;
    final s = context.s;
    // Бичихийн өмнө тоглуулж буй хариуг зогсооно.
    await _stopPlayback();
    try {
      final rec = _recorder ??= AudioRecorder();
      if (!await rec.hasPermission()) {
        if (mounted) showSnack(context, s('voice.err.permission'));
        return;
      }
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}${Platform.pathSeparator}'
          'mindful_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await rec.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
      _tempFiles.add(path);
      if (!mounted) return;
      setState(() => _recording = true);
      _pulse.repeat(reverse: true);
      _recordTimer = Timer(_maxRecording, () => unawaited(_finishRecording()));
    } catch (_) {
      if (mounted) showSnack(context, s('voice.err.record'));
    }
  }

  Future<void> _finishRecording() async {
    if (!_recording) return;
    _recordTimer?.cancel();
    _pulse
      ..stop()
      ..value = 0;
    setState(() => _recording = false);
    String? path;
    try {
      path = await _recorder?.stop();
    } catch (_) {}
    if (path == null || !mounted) return;
    await _c.sendVoice(path);
  }

  // ------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = context.s;
    final name = context.app.user?.firstName ?? '';

    return Scaffold(
      backgroundColor: p.page,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _c,
          builder: (context, _) {
            final c = _c;
            final messages = c.history;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                  child: Row(
                    children: [
                      RoundButton(
                        icon: AppIcons.back,
                        onTap: () => Navigator.of(context).maybePop(),
                        tooltip: s('common.back'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Eyebrow(s('chat.eyebrow')),
                            Text(
                              s('chat.title'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (messages.isNotEmpty && !c.busy) ...[
                        const SizedBox(width: 12),
                        RoundButton(
                          key: const Key('chat_clear'),
                          icon: AppIcons.trash,
                          tooltip: s('chat.clear'),
                          onTap: () => unawaited(_confirmClear()),
                        ),
                      ],
                      if (c.voice.isAvailable) ...[
                        const SizedBox(width: 12),
                        RoundButton(
                          key: const Key('chat_speaker'),
                          icon: c.speakerOn ? AppIcons.speakerHigh : AppIcons.speakerSlash,
                          tooltip: s(c.speakerOn ? 'voice.speakerOn' : 'voice.speakerOff'),
                          onTap: () {
                            c.setSpeaker(!c.speakerOn);
                            if (!c.speakerOn) unawaited(_stopPlayback());
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: messages.isEmpty && !c.busy && c.error == null
                      ? (_loadingHistory
                          ? const SizedBox.shrink()
                          : _EmptyChat(name: name, onPick: _sendSuggestion))
                      : ListView(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                          children: [
                            for (final m in messages) _Bubble(message: m),
                            if (c.busy)
                              _StatusBubble(
                                text: s(c.transcribing ? 'voice.transcribing' : 'chat.thinking'),
                              ),
                            if (c.error != null && !c.busy)
                              _ErrorBubble(
                                text: s(c.error!),
                                onRetry: c.canRetry ? () => unawaited(c.retry()) : null,
                              ),
                          ],
                        ),
                ),
                _InputBar(
                  controller: _input,
                  busy: c.busy,
                  recording: _recording,
                  micAvailable: c.voice.isAvailable,
                  pulse: _pulse,
                  onSend: _sendText,
                  onMic: () => unawaited(_toggleRecording()),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Хоосон чатын мэндчилгээ ба 3 санал болгох өгүүлбэр.
class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.name, required this.onPick});

  final String name;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = context.s;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      children: [
        EmptyState(
          icon: AppIcons.sparkle,
          title: s.f('chat.hello', {'name': name}),
          message: s('chat.helloSub'),
        ),
        for (var i = 1; i <= 3; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SoftCard(
              key: Key('chat_sug_$i'),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              onTap: () => onPick(s('chat.sug$i')),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      s('chat.sug$i'),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Icon(AppIcons.arrowRight, size: 16, color: p.muted),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          s('chat.note'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: p.muted),
        ),
      ],
    );
  }
}

/// Нэг мессежийн бөмбөлөг: хэрэглэгч баруун, туслах зүүн талд.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final AiMessage message;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final user = message.isUser;
    return _BubbleShell(
      alignRight: user,
      color: user ? p.forest : p.card,
      child: Text(
        message.text,
        style: TextStyle(
          fontSize: 14,
          height: 1.5,
          color: user ? p.onForest : p.ink,
        ),
      ),
    );
  }
}

/// "Бодож байна…" төлөв.
class _StatusBubble extends StatelessWidget {
  const _StatusBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return _BubbleShell(
      key: const Key('chat_thinking'),
      alignRight: false,
      color: p.card,
      child: Text(text, style: TextStyle(fontSize: 13, height: 1.5, color: p.muted)),
    );
  }
}

/// Зөөлөн алдааны бөмбөлөг + дахин оролдох.
class _ErrorBubble extends StatelessWidget {
  const _ErrorBubble({required this.text, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = context.s;
    return _BubbleShell(
      key: const Key('chat_error'),
      alignRight: false,
      color: p.soft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: TextStyle(fontSize: 12.5, height: 1.5, color: p.muted)),
          if (onRetry != null)
            TextButton(
              key: const Key('chat_retry'),
              onPressed: onRetry,
              child: Text(
                s('chat.retry'),
                style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }
}

class _BubbleShell extends StatelessWidget {
  const _BubbleShell({
    required this.alignRight,
    required this.color,
    required this.child,
    super.key,
  });

  final bool alignRight;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final max = MediaQuery.sizeOf(context).width * .78;
    const r = Radius.circular(20);
    const tail = Radius.circular(6);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: alignRight ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: max),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.only(
                topLeft: r,
                topRight: r,
                bottomLeft: alignRight ? r : tail,
                bottomRight: alignRight ? tail : r,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Доод талын бичих мөр: микрофон, текст талбар, илгээх товч.
class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.busy,
    required this.recording,
    required this.micAvailable,
    required this.pulse,
    required this.onSend,
    required this.onMic,
  });

  final TextEditingController controller;
  final bool busy;
  final bool recording;
  final bool micAvailable;
  final Animation<double> pulse;
  final VoidCallback onSend;
  final VoidCallback onMic;

  static const _red = Color(0xFFD9534F);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = context.s;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (micAvailable) ...[
            ScaleTransition(
              scale: Tween<double>(begin: 1, end: 1.12).animate(pulse),
              child: Tooltip(
                message: s(recording ? 'voice.stop' : 'voice.mic'),
                child: Material(
                  key: const Key('chat_mic'),
                  color: recording ? _red : p.card,
                  shape: const CircleBorder(),
                  elevation: 2,
                  shadowColor: const Color(0x152A3E36),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: busy && !recording ? null : onMic,
                    child: SizedBox.square(
                      dimension: 46,
                      child: Icon(
                        recording ? AppIcons.stop : AppIcons.microphone,
                        size: 22,
                        color: recording ? Colors.white : (busy ? p.muted : p.ink),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: recording
                ? Container(
                    height: 46,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(23),
                    ),
                    child: Text(
                      s('voice.listening'),
                      key: const Key('chat_listening'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _red,
                      ),
                    ),
                  )
                : TextField(
                    key: const Key('chat_input'),
                    controller: controller,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => onSend(),
                    style: const TextStyle(fontSize: 14, height: 1.4),
                    decoration: InputDecoration(
                      hintText: s('chat.hint'),
                      hintStyle: TextStyle(fontSize: 13, color: p.muted.withAlpha(160)),
                      filled: true,
                      fillColor: p.card,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(23),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          RoundButton(
            key: const Key('chat_send'),
            icon: AppIcons.send,
            size: 46,
            enabled: !busy && !recording,
            onTap: onSend,
            tooltip: s('chat.send'),
          ),
        ],
      ),
    );
  }
}
