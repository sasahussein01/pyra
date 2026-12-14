import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../glass.dart';
import '../python.dart';
import '../theme.dart';

class _Entry {
  _Entry(this.input, this.output, this.ok);
  final String input;
  final String output;
  final bool ok;
}

/// An interactive prompt: every line goes through the same interpreter the
/// editor uses, and the namespace survives between lines.
class ReplScreen extends StatefulWidget {
  const ReplScreen({super.key});

  @override
  State<ReplScreen> createState() => _ReplScreenState();
}

class _ReplScreenState extends State<ReplScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<_Entry> _history = [];
  final List<String> _recall = [];
  int _recallIndex = -1;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _history.add(_Entry(
      '',
      'Pyra console · Python ${AppScope0.version}\nType Python and press enter. Try: 2**10',
      true,
    ));
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _submit(String raw) async {
    final code = raw.trimRight();
    if (code.isEmpty) return;
    _recall.add(code);
    _recallIndex = -1;
    setState(() => _busy = true);
    String output;
    var ok = true;
    try {
      output = await Pyra.repl(code);
    } catch (e) {
      output = '$e';
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _history.add(_Entry(code, output.isEmpty ? '' : output, ok));
      _input.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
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
                padding: const EdgeInsets.fromLTRB(6, 8, 10, 6),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.arrow_back_rounded, color: c.ink),
                    ),
                    Expanded(
                      child: Text(
                        'Console',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () async {
                        await Pyra.replReset();
                        if (!context.mounted) return;
                        setState(() => _history.clear());
                      },
                      icon: Icon(Icons.restart_alt_rounded, color: c.inkSoft),
                    ),
                    IconButton(
                      onPressed: () {
                        final text = _history
                            .map((e) => '>>> ${e.input}\n${e.output}')
                            .join('\n');
                        Clipboard.setData(ClipboardData(text: text));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Session copied'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      icon: Icon(Icons.copy_rounded, color: c.inkSoft),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: GlassPanel(
                    padding: EdgeInsets.zero,
                    tint: const Color(0xFF05070C),
                    opacity: 0.94,
                    fill: true,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.lg),
                      child: ListView(
                        controller: _scroll,
                        padding: const EdgeInsets.all(14),
                        children: [
                          for (final entry in _history) ...[
                            if (entry.input.isNotEmpty)
                              Text(
                                '>>> ${entry.input}',
                                style: const TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 12.5,
                                  height: 1.5,
                                  color: Color(0xFF8E9EFF),
                                ),
                              ),
                            if (entry.output.isNotEmpty)
                              SelectableText(
                                entry.output,
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 12.5,
                                  height: 1.5,
                                  color: entry.ok
                                      ? const Color(0xFFE6ECF8)
                                      : const Color(0xFFFF8A93),
                                ),
                              ),
                          ],
                          if (_busy)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: GlassPanel(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  radius: Radii.md,
                  child: Row(
                    children: [
                      Text(
                        '>>>',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 13,
                          color: c.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _input,
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 13,
                            color: c.ink,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: 'python expression',
                            hintStyle: TextStyle(color: c.inkFaint, fontSize: 12.5),
                          ),
                          onSubmitted: _submit,
                          onChanged: (_) {},
                        ),
                      ),
                      IconButton(
                        onPressed: () => _submit(_input.text),
                        icon: Icon(Icons.keyboard_return_rounded,
                            size: 20, color: c.primary),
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
}

class AppScope0 {
  static const version = '3.12';
}
