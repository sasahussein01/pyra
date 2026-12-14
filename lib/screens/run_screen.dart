import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../glass.dart';
import 'tk_window_screen.dart';
import '../python.dart';
import '../theme.dart';

class _Seg {
  _Seg(this.text, this.color);
  final String text;
  final Color color;
}

/// The run page: a real console attached to the embedded interpreter.
class RunScreen extends StatefulWidget {
  const RunScreen({super.key, required this.code, required this.fileName});

  final String code;
  final String fileName;

  @override
  State<RunScreen> createState() => _RunScreenState();
}

class _RunScreenState extends State<RunScreen> {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _stdin = TextEditingController();
  final List<_Seg> _segments = [];
  final StringBuffer _plain = StringBuffer();

  late final String _runId =
      'run-${DateTime.now().microsecondsSinceEpoch}';
  StreamSubscription<RunEvent>? _sub;
  Timer? _flush;

  bool _running = true;
  bool _dirty = true;
  int? _exitCode;
  double _elapsed = 0;
  String? _stdinPrompt;
  bool _wrap = false;

  @override
  void initState() {
    super.initState();
    _append('${widget.fileName}  ·  ${DateTime.now().toIso8601String().substring(11, 19)}\n',
        _logMeta);
    _sub = Pyra.events.listen(_onEvent);
    _flush = Timer.periodic(const Duration(milliseconds: 90), (_) {
      if (_dirty && mounted) {
        setState(() => _dirty = false);
        _scrollToEnd();
      }
    });
    Pyra.run(runId: _runId, code: widget.code, name: widget.fileName).catchError((e) {
      if (mounted) {
        setState(() {
          _append('failed to start: $e\n', _logErr);
          _running = false;
          _exitCode = 1;
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _flush?.cancel();
    _scroll.dispose();
    _stdin.dispose();
    super.dispose();
  }

  void _append(String text, Color color) {
    _segments.add(_Seg(text, color));
    _plain.write(text);
    _dirty = true;
  }

  bool _tkOpened = false;

  void _onEvent(RunEvent event) {
    if (event.type == 'tk') {
      if (!_tkOpened && event.text.contains('"op": "window"')) {
        _tkOpened = true;
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const TkWindowScreen()),
        );
      }
      return;
    }
    if (event.runId != _runId) return;
    final c = AppColors.of(context);
    switch (event.type) {
      case 'output':
        _append(event.text, event.stream == 'stderr' ? _logErr : _logText);
        break;
      case 'stdin_request':
        setState(() {
          _stdinPrompt = event.text;
        });
        break;
      case 'exit':
        final data = event.data ?? const {};
        final status = (data['status'] as num?)?.toInt() ?? 0;
        final elapsed = (data['elapsed'] as num?)?.toDouble() ?? 0;
        setState(() {
          _running = false;
          _exitCode = status;
          _elapsed = elapsed;
          _append(
            '\n${status == 0 ? "exited with code 0" : "exited with code $status"}  ·  ${elapsed.toStringAsFixed(2)}s\n',
            status == 0 ? _logMeta : _logErr,
          );
        });
        _scrollToEnd();
        break;
    }
  }

  void _scrollToEnd() {
    if (!_scroll.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _copyAll() {
    Clipboard.setData(ClipboardData(text: _plain.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Full log copied'), duration: Duration(seconds: 2)),
    );
  }

  void _clear() {
    setState(() {
      _segments.clear();
      _plain.clear();
    });
  }

  Future<void> _stop() async {
    await Pyra.stop(_runId);
    setState(() => _append('\nstop requested\n', _logMeta));
  }

  // Console colours are fixed, not themed: a terminal stays a terminal in both
  // light and dark, and the only colour is the error red.
  static const _logText = Color(0xFFD3D7DC);
  static const _logErr = Color(0xFFD08B84);
  static const _logMeta = Color(0xFF8B9096);

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: AuroraBackdrop(
          child: Column(
            children: [
              BlackBar(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_rounded,
                            color: Colors.white),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Console',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              widget.fileName,
                              style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 11,
                                color: Color(0xFF8B8F95),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _RunChip(
                        running: _running,
                        exitCode: _exitCode,
                        onTap: _running ? _stop : null,
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert_rounded,
                            color: Colors.white),
                        color: c.surface,
                        onSelected: (value) {
                          switch (value) {
                            case 'copy':
                              _copyAll();
                            case 'clear':
                              _clear();
                            case 'stop':
                              _stop();
                            case 'wrap':
                              setState(() => _wrap = !_wrap);
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                              value: 'copy', child: Text('Copy full log')),
                          const PopupMenuItem(
                              value: 'wrap', child: Text('Toggle word wrap')),
                          const PopupMenuItem(value: 'clear', child: Text('Clear')),
                          if (_running)
                            const PopupMenuItem(
                                value: 'stop', child: Text('Stop')),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                          child: GlassPanel(
                            padding: EdgeInsets.zero,
                            radius: Radii.lg,
                            tint: const Color(0xFF0B0C0E),
                            opacity: 0.97,
                            fill: true,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(Radii.lg),
                              child: Scrollbar(
                                controller: _scroll,
                                child: SingleChildScrollView(
                                  controller: _scroll,
                                  padding: const EdgeInsets.all(14),
                                  child: SelectableText.rich(
                                    TextSpan(
                                      children: [
                                        for (final seg in _segments)
                                          TextSpan(
                                            text: seg.text,
                                            style: TextStyle(
                                              fontFamily: 'JetBrainsMono',
                                              fontSize: 12.5,
                                              height: 1.55,
                                              color: seg.color,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_stdinPrompt != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                          child: GlassPanel(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            radius: Radii.md,
                            child: Row(
                              children: [
                                Text(
                                  'stdin',
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 11,
                                    color: c.inkSoft,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _stdin,
                                    autofocus: true,
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 13,
                                      color: c.ink,
                                    ),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      hintText: _stdinPrompt!.isEmpty
                                          ? 'type a line…'
                                          : _stdinPrompt,
                                      hintStyle: TextStyle(
                                          color: c.inkFaint, fontSize: 12),
                                      border: InputBorder.none,
                                    ),
                                    onSubmitted: (value) {
                                      _append('$value\n', _logText);
                                      Pyra.sendInput(_runId, value);
                                      setState(() {
                                        _stdinPrompt = null;
                                        _stdin.clear();
                                      });
                                    },
                                  ),
                                ),
                                IconButton(
                                  icon: Icon(Icons.keyboard_return_rounded,
                                      color: c.inkSoft, size: 20),
                                  onPressed: () {
                                    final value = _stdin.text;
                                    _append('$value\n', _logText);
                                    Pyra.sendInput(_runId, value);
                                    setState(() {
                                      _stdinPrompt = null;
                                      _stdin.clear();
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 14, 10),
                        child: Row(
                          children: [
                            _chip(context, Icons.memory_rounded,
                                _running ? 'interpreting' : '${_elapsed.toStringAsFixed(2)}s'),
                            const SizedBox(width: 10),
                            _chip(
                                context,
                                Icons.notes_rounded,
                                '${_plain.toString().split("\n").length} lines'),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: _copyAll,
                              icon: Icon(Icons.copy_rounded,
                                  size: 16, color: c.inkSoft),
                              label: Text(
                                'Copy all',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: c.ink,
                                ),
                              ),
                            ),
                            if (_running)
                              TextButton.icon(
                                onPressed: _stop,
                                icon: Icon(Icons.stop_rounded,
                                    size: 16, color: c.danger),
                                label: Text(
                                  'Stop',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: c.danger,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, IconData icon, String label) {
    final c = AppColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: c.inkFaint),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
              fontFamily: 'JetBrainsMono', fontSize: 11, color: c.inkFaint),
        ),
      ],
    );
  }
}

/// Quiet run-state chip for the black bar.
class _RunChip extends StatelessWidget {
  const _RunChip({required this.running, required this.exitCode, this.onTap});

  final bool running;
  final int? exitCode;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final failed = !running && (exitCode ?? 0) != 0;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.pill),
        onTap: onTap,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: failed
                      ? const Color(0xFFD08B84)
                      : Colors.white.withValues(alpha: 0.55),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                running ? 'running' : (failed ? 'exit ${exitCode ?? 0}' : 'done'),
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: failed
                      ? const Color(0xFFE0A9A3)
                      : Colors.white.withValues(alpha: 0.82),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Parses the self-test JSON the runtime returns, for the About screen.
Map<String, dynamic> parseSelftest(String raw) {
  try {
    final value = jsonDecode(raw);
    if (value is Map<String, dynamic>) return value;
  } catch (_) {}
  return {'checks': <dynamic>[]};
}
