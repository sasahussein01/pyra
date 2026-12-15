import 'dart:convert';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../glass.dart';
import '../python.dart';
import '../theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final s = app.settings;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 12, 4),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.arrow_back_rounded, color: c.ink),
                    ),
                    Text(
                      'Settings',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
                  children: [
                    _section(context, 'APPEARANCE'),
                    _card(context, [
                      _row(
                        context,
                        'Theme',
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          style: ButtonStyle(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.selected)
                                  ? c.ink
                                  : c.surface,
                            ),
                            foregroundColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.selected)
                                  ? c.surface
                                  : c.inkSoft,
                            ),
                            side: WidgetStatePropertyAll(
                              BorderSide(color: c.line),
                            ),
                            textStyle: WidgetStatePropertyAll(
                              TextStyle(fontFamily: 'Inter', fontSize: 12),
                            ),
                          ),
                          segments: const [
                            ButtonSegment(value: 'light', label: Text('Light')),
                            ButtonSegment(value: 'dark', label: Text('Dark')),
                            ButtonSegment(value: 'system', label: Text('Auto')),
                          ],
                          selected: {s.themeMode},
                          onSelectionChanged: (value) =>
                              app.updateSettings((x) => x.themeMode = value.first),
                        ),
                      ),
                    ]),
                    _section(context, 'EDITOR'),
                    _card(context, [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Colour theme',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                color: c.ink,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                GestureDetector(
                                  onTap: () =>
                                      app.updateSettings((x) => x.editorTheme = 'auto'),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: c.surfaceAlt,
                                      borderRadius:
                                          BorderRadius.circular(Radii.sm),
                                      border: Border.all(
                                        color: s.editorTheme == 'auto'
                                            ? c.primary
                                            : c.line,
                                        width: s.editorTheme == 'auto' ? 2 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.brightness_auto_rounded,
                                            size: 13, color: c.inkSoft),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Match theme',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 11.5,
                                            color: c.ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                for (final palette in EditorPalette.all)
                                  GestureDetector(
                                    onTap: () => app.updateSettings(
                                        (x) => x.editorTheme = palette.id),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: palette.bg,
                                        borderRadius:
                                            BorderRadius.circular(Radii.sm),
                                        border: Border.all(
                                          color: s.editorTheme == palette.id
                                              ? c.primary
                                              : c.line,
                                          width: s.editorTheme == palette.id ? 2 : 1,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'def',
                                            style: TextStyle(
                                              fontFamily: 'JetBrainsMono',
                                              fontSize: 12,
                                              color: palette.keyword,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            palette.label,
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 11.5,
                                              color: palette.text,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 20, color: c.line),
                      Row(
                        children: [
                          Text(
                            'Font size',
                            style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: c.ink),
                          ),
                          Expanded(
                            child: Slider(
                              value: s.fontSize,
                              min: 11,
                              max: 22,
                              divisions: 11,
                              activeColor: c.primary,
                              label: '${s.fontSize.round()}',
                              onChanged: (value) =>
                                  app.updateSettings((x) => x.fontSize = value),
                            ),
                          ),
                          SizedBox(
                            width: 30,
                            child: Text(
                              '${s.fontSize.round()}',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 12,
                                color: c.inkSoft,
                              ),
                            ),
                          ),
                        ],
                      ),
                      _row(
                        context,
                        'Tab size',
                        SegmentedButton<int>(
                          showSelectedIcon: false,
                          style: ButtonStyle(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.selected)
                                  ? c.ink
                                  : c.surface,
                            ),
                            foregroundColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.selected)
                                  ? c.surface
                                  : c.inkSoft,
                            ),
                            side: WidgetStatePropertyAll(
                              BorderSide(color: c.line),
                            ),
                            textStyle: WidgetStatePropertyAll(
                              TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12),
                            ),
                          ),
                          segments: const [
                            ButtonSegment(value: 2, label: Text('2')),
                            ButtonSegment(value: 4, label: Text('4')),
                            ButtonSegment(value: 8, label: Text('8')),
                          ],
                          selected: {s.tabSize},
                          onSelectionChanged: (value) =>
                              app.updateSettings((x) => x.tabSize = value.first),
                        ),
                      ),
                      _switch(context, 'Line numbers', s.lineNumbers,
                          (v) => app.updateSettings((x) => x.lineNumbers = v)),
                      _switch(context, 'Lint while typing', s.lintOnType,
                          (v) => app.updateSettings((x) => x.lintOnType = v)),
                      _switch(context, 'Format on save', s.formatOnSave,
                          (v) => app.updateSettings((x) => x.formatOnSave = v)),
                      _switch(context, 'Real Tk window', app.tkRenderer,
                          (v) => app.setTkRenderer(v)),
                      FutureBuilder<String>(future: Pyra.tkRendererState(), builder: (_, snapshot) =>
                        _info(context, 'Tk renderer', app.tkRenderer ? (snapshot.data ?? 'Checking') : 'App')),
                    ]),
                    _section(context, 'RUNTIME'),
                    _card(context, [
                      _info(context, 'Python', '${app.python['version'] ?? '…'}'),
                      _info(context, 'Platform', '${app.python['platform'] ?? '…'}'),
                      _info(context, 'Implementation', '${app.python['implementation'] ?? '…'}'),
                      _info(
                        context,
                        'Bundled packages',
                        '${(app.python['packages'] as List?)?.length ?? 0}',
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 42,
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const AboutScreen()),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.primary,
                            side: BorderSide(color: c.line),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(Radii.md),
                            ),
                          ),
                          icon: const Icon(Icons.science_outlined, size: 18),
                          label: const Text(
                            'Run the self test',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(BuildContext context, String label) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 10.5,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: c.inkFaint,
        ),
      ),
    );
  }

  Widget _card(BuildContext context, List<Widget> children) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  Widget _row(BuildContext context, String label, Widget trailing) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(label, style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: c.ink)),
          const Spacer(),
          trailing,
        ],
      ),
    );
  }

  Widget _switch(BuildContext context, String label, bool value, ValueChanged<bool> onChanged) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(label, style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: c.ink)),
          const Spacer(),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: c.primary,
          ),
        ],
      ),
    );
  }

  Widget _info(BuildContext context, String label, String value) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label, style: TextStyle(fontFamily: 'Inter', fontSize: 12.5, color: c.inkSoft)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 11.5,
                color: c.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key, this.autoRun = false});

  final bool autoRun;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  Map<String, dynamic>? _result;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoRun) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _run());
    }
  }

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      final raw = await Pyra.selftest();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (mounted) setState(() => _result = decoded);
    } catch (e) {
      if (mounted) setState(() => _result = {'error': '$e'});
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final checks = (_result?['checks'] as List?) ?? const [];
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 12, 4),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.arrow_back_rounded, color: c.ink),
                    ),
                    Text(
                      'About Pyra',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
                  children: [
                    GlassPanel(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pyra',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                              color: c.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'A Python IDE that runs CPython on your phone. Real '
                            'interpreter, real linter, real formatter, real pip.',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              height: 1.5,
                              color: c.inkSoft,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Python ${app.python['version'] ?? '…'} · '
                            '${app.python['platform'] ?? ''} · '
                            '${(app.python['packages'] as List?)?.length ?? 0} packages',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11.5,
                              color: c.inkFaint,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 46,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _run,
                        style: FilledButton.styleFrom(
                          backgroundColor: c.primary,
                          foregroundColor: c.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(Radii.md),
                          ),
                        ),
                        icon: _busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.science_outlined, size: 18),
                        label: Text(
                          _busy ? 'Checking the interpreter…' : 'Run self test',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (checks.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: c.surface.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(Radii.lg),
                          border: Border.all(color: c.line),
                        ),
                        child: Column(
                          children: [
                            for (final check in checks.whereType<Map>())
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      check['ok'] == true
                                          ? Icons.check_circle_rounded
                                          : Icons.cancel_rounded,
                                      size: 15,
                                      color: check['ok'] == true ? c.success : c.danger,
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 92,
                                      child: Text(
                                        '${check['name']}',
                                        style: TextStyle(
                                          fontFamily: 'JetBrainsMono',
                                          fontSize: 11.5,
                                          color: c.ink,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        '${check['detail']}',
                                        style: TextStyle(
                                          fontFamily: 'JetBrainsMono',
                                          fontSize: 10.5,
                                          height: 1.4,
                                          color: c.inkFaint,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text(
                      'Built with Chaquopy (CPython 3.12 for Android), pyflakes, '
                      'autopep8 and the liquid_glass_widgets material. Fonts: '
                      'Inter and JetBrains Mono (OFL).',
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
            ],
          ),
        ),
      ),
    );
  }
}
