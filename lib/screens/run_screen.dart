import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../glass.dart';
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
    _append('▶ ${widget.fileName}  ·  ${DateTime.now().toIso8601String().substring(11, 19)}\n',
        const Color(0xFF7C8CFF));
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
          _append('failed to start: $e\n', const Color(0xFFFF6B76));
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

  void _onEvent(RunEvent event) {
    if (event.runId != _runId) return;
    final c = AppColors.of(context);
    switch (event.type) {
      case 'output':
        if (event.stream == 'stderr') {
          _append(event.text, c.danger);
        } else {
          _append(event.text, c.ink);
        }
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
            '\n${status == 0 ? "✓" : "✕"} exited with code $status  ·  ${elapsed.toStringAsFixed(2)}s\n',
            status == 0 ? c.success : c.danger,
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
    setState(() => _append('\n■ stop requested\n', AppColors.of(context).warn));
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 10, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.arrow_back_rounded, color: c.ink),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Console',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: c.ink,
                            ),
                          ),
                          Text(
                            widget.fileName,
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11.5,
                              color: c.inkFaint,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_running)
                      StatusPill(
                        label: 'running',
                        color: c.primary,
                        icon: Icons.bolt_rounded,
                        onTap: _stop,
                      )
                    else
                      StatusPill(
                        label: _exitCode == 0 ? 'done' : 'exit ${_exitCode ?? 0}',
                        color: _exitCode == 0 ? c.success : c.danger,
                        icon: _exitCode == 0
                            ? Icons.check_circle_rounded
                            : Icons.error_rounded,
                      ),
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert_rounded, color: c.inkSoft),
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
                          case 'share':
                            _copyAll();
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'copy', child: Text('Copy full log')),
                        const PopupMenuItem(value: 'wrap', child: Text('Toggle word wrap')),
                        const PopupMenuItem(value: 'clear', child: Text('Clear')),
                        if (_running)
                          const PopupMenuItem(value: 'stop', child: Text('Stop')),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: GlassPanel(
                    padding: EdgeInsets.zero,
                    radius: Radii.lg,
                    tint: const Color(0xFF05070C),
                    opacity: 0.94,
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
                                      height: 1.5,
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
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    radius: Radii.md,
                    child: Row(
                      children: [
                        Text(
                          'stdin',
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 11,
                            color: c.primary,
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
                              hintText: _stdinPrompt!.isEmpty ? 'type a line…' : _stdinPrompt,
                              hintStyle: TextStyle(color: c.inkFaint, fontSize: 12),
                              border: InputBorder.none,
                            ),
                            onSubmitted: (value) {
                              _append('$value\n', c.ink);
                              Pyra.sendInput(_runId, value);
                              setState(() {
                                _stdinPrompt = null;
                                _stdin.clear();
                              });
                            },
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.keyboard_return_rounded, color: c.primary, size: 20),
                          onPressed: () {
                            final value = _stdin.text;
                            _append('$value\n', c.ink);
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
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(
                  children: [
                    _chip(context, Icons.memory_rounded,
                        _running ? 'interpreting' : '${_elapsed.toStringAsFixed(2)}s'),
                    const SizedBox(width: 8),
                    _chip(context, Icons.notes_rounded, '${_plain.toString().split("\n").length} lines'),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _copyAll,
                      icon: Icon(Icons.copy_rounded, size: 16, color: c.primary),
                      label: Text(
                        'Copy all',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: c.primary,
                        ),
                      ),
                    ),
                    if (_running)
                      TextButton.icon(
                        onPressed: _stop,
                        icon: Icon(Icons.stop_rounded, size: 16, color: c.danger),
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
          style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, color: c.inkFaint),
        ),
      ],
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
