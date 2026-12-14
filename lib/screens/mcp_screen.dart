import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../glass.dart';
import '../mcp/mcp_service.dart';
import '../theme.dart';

/// The MCP screen: one code to copy, one switch, and a live account of what
/// the connected agent has been doing.
class McpScreen extends StatefulWidget {
  const McpScreen({super.key, this.autoStart = false});

  final bool autoStart;

  @override
  State<McpScreen> createState() => _McpScreenState();
}

class _McpScreenState extends State<McpScreen> {
  final McpService _mcp = McpService.instance;

  @override
  void initState() {
    super.initState();
    _mcp.addListener(_tick);
    if (widget.autoStart && !_mcp.running) _mcp.start();
  }

  @override
  void dispose() {
    _mcp.removeListener(_tick);
    super.dispose();
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final running = _mcp.running;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: AuroraBackdrop(
          child: Column(
            children: [
              BlackBar(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 10, 6),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                      ),
                      const Expanded(
                        child: Text(
                          'MCP',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Container(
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
                                color: running
                                    ? Colors.white.withValues(alpha: 0.75)
                                    : Colors.white.withValues(alpha: 0.3),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              running ? 'listening' : 'off',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.82),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SafeArea(
                  top: false,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 16, 14, 30),
                    children: [
                      Text(
                        'PAIRING CODE',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10.5,
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w700,
                          color: c.inkFaint,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.fromLTRB(18, 20, 14, 18),
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(Radii.lg),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SelectableText(
                              _mcp.pairingCode,
                              style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 19,
                                letterSpacing: 1.6,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Text(
                                  'relay: ntfy.sh · polls every 1.4s',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11,
                                    color: Colors.white.withValues(alpha: 0.55),
                                  ),
                                ),
                                const Spacer(),
                                TextButton.icon(
                                  onPressed: () {
                                    Clipboard.setData(
                                        ClipboardData(text: _mcp.pairingCode));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Pairing code copied'),
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.copy_rounded,
                                      size: 15, color: Colors.white),
                                  label: const Text(
                                    'Copy',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 46,
                        child: FilledButton(
                          onPressed: () {
                            if (running) {
                              _mcp.stop();
                            } else {
                              _mcp.start();
                            }
                            setState(() {});
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: running ? c.surfaceAlt : c.ink,
                            foregroundColor: running ? c.ink : c.surface,
                            side: BorderSide(color: c.line),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(Radii.md),
                            ),
                          ),
                          child: Text(
                            running ? 'Stop listening' : 'Start listening',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          _stat(context, 'requests', '${_mcp.handled}'),
                          const SizedBox(width: 10),
                          _stat(context, 'last',
                              _mcp.lastRequestAt == null ? '—' : _clock(_mcp.lastRequestAt!)),
                          const SizedBox(width: 10),
                          _stat(context, 'method', _mcp.lastMethod ?? '—'),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'WHAT THE AGENT CAN DO',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10.5,
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w700,
                          color: c.inkFaint,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(Radii.lg),
                          border: Border.all(color: c.line),
                        ),
                        child: Column(
                          children: [
                            for (final tool in McpService.tools)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 7),
                                child: Row(
                                  children: [
                                    Text(
                                      tool,
                                      style: TextStyle(
                                        fontFamily: 'JetBrainsMono',
                                        fontSize: 12,
                                        color: c.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'ACTIVITY',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10.5,
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w700,
                          color: c.inkFaint,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(14),
                        constraints: const BoxConstraints(minHeight: 90),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(Radii.lg),
                          border: Border.all(color: c.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_mcp.activity.isEmpty)
                              Text(
                                'Nothing yet. Start listening and send a request.',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12,
                                  color: c.inkFaint,
                                ),
                              ),
                            for (final line in _mcp.activity.take(12))
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Text(
                                  line,
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 11,
                                    color: c.inkSoft,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'The phone cannot accept incoming connections, so the app '
                        'reaches out instead: it polls the relay for JSON-RPC and '
                        'posts replies back. The pairing code names the two topics, '
                        'so anyone holding it can drive the editor.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11.5,
                          height: 1.5,
                          color: c.inkFaint,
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

  Widget _stat(BuildContext context, String label, String value) {
    final c = AppColors.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: c.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 10,
                letterSpacing: 0.8,
                color: c.inkFaint,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 12,
                color: c.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _clock(DateTime at) =>
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}:${at.second.toString().padLeft(2, '0')}';
}
