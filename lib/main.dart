import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'editor/code_editor.dart';
import 'glass.dart';
import 'python.dart';
import 'mcp/mcp_service.dart';
import 'screens/files_screen.dart';
import 'screens/mcp_screen.dart';
import 'screens/packages_screen.dart';
import 'screens/repl_screen.dart';
import 'screens/run_screen.dart';
import 'screens/settings_screen.dart';
import 'theme.dart';

void main() {
  runApp(const PyraApp());
}

class PyraApp extends StatefulWidget {
  const PyraApp({super.key});

  @override
  State<PyraApp> createState() => _PyraAppState();
}

class _PyraAppState extends State<PyraApp> {
  final AppState _state = AppState();
  final GlobalKey<NavigatorState> _nav = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _state.boot().then((_) {
      _state.loadTkRenderer();
      return _openRequestedScreen();
    });
  }

  String _consoleCode = '';

  /// CI (and a share intent later) can ask for a screen by name.
  Future<void> _openRequestedScreen() async {
    final screen = await Pyra.initialScreen();
    if (screen == 'nativeprobe') {
      await const MethodChannel('pyra/python').invokeMethod<bool>('nativeProbe');
      return;
    }
    final demo = await Pyra.demoArg();
    final mcpCode = await Pyra.mcpCodeArg();
    if (screen == 'console' && demo.isNotEmpty) {
      final text = await Pyra.readFile(demo);
      _consoleCode = text.isEmpty ? _state.controller.text : text;
    }
    if (mcpCode.isNotEmpty) McpService.instance.configure(mcpCode);
    final nav = _nav.currentState;
    if (screen.isEmpty || nav == null) return;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final route = switch (screen) {
      'packages' => MaterialPageRoute<void>(
          builder: (_) => PackagesScreen(demo: demo)),
      'settings' => MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
      'about' => MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
      'selftest' => MaterialPageRoute<void>(
          builder: (_) => const AboutScreen(autoRun: true)),
      'repl' => MaterialPageRoute<void>(builder: (_) => const ReplScreen()),
      'files' => MaterialPageRoute<void>(builder: (_) => const FilesScreen()),
      'mcp' => MaterialPageRoute<void>(
          builder: (_) => McpScreen(autoStart: mcpCode.isNotEmpty)),
      'console' => MaterialPageRoute<void>(
          builder: (_) => RunScreen(
                code: _consoleCode,
                fileName: demo.isEmpty ? _state.fileName : demo,
              )),
      _ => null,
    };
    if (route != null) nav.push(route);

  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _state,
      builder: (context, _) {
        return AppScope(
          state: _state,
          child: MaterialApp(
            navigatorKey: _nav,
            title: 'Pyra',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: _state.settings.mode,
            home: const HomeScreen(),
          ),
        );
      },
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final GlobalKey<ScaffoldState> _scaffold = GlobalKey<ScaffoldState>();
  final GlobalKey<CodeEditorState> _editorKey = GlobalKey<CodeEditorState>();
  TextCursor _cursor = const TextCursor(1, 1);

  @override
  void initState() {
    super.initState();
    // A capture asks for the problems sheet by name: a tap is one screen size
    // away from missing, and the sheet is what the badge opens.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (await Pyra.sheetArg() != '1') return;
      await Future<void>.delayed(const Duration(seconds: 8));
      if (mounted) _showProblems(context, AppScope.of(context));
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final palette = EditorPalette.resolve(
      app.settings.editorTheme,
      Theme.of(context).brightness,
    );
    // the controller paints the code, so it needs the current colours and the
    // current problems before the field builds its spans
    app.controller.palette = palette;
    app.controller.errors = app.errors;

    return Scaffold(
      key: _scaffold,
      backgroundColor: Colors.transparent,
      drawer: _AppDrawer(
        scaffoldKey: _scaffold,
        editorKey: _editorKey,
        onFind: () => _showFind(context, app),
      ),
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: AuroraBackdrop(
        child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.black,
                  border: Border(
                    bottom: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
                child: _Header(
                  onMenu: () => _scaffold.currentState?.openDrawer(),
                  onRun: () => _run(context, app),
                  onErrors: () => _showProblems(context, app),
                ),
              ),
              if (app.openTabs.length > 1)
                SizedBox(
                  height: 42,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    scrollDirection: Axis.horizontal,
                    itemCount: app.openTabs.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 4),
                    itemBuilder: (context, index) {
                      final path = app.openTabs[index];
                      return Tooltip(
                        message: path,
                        child: InputChip(
                          label: Text(path.split('/').last),
                          selected: path == app.fileName,
                          showCheckmark: false,
                          onSelected: (_) => app.openFile(path),
                          onDeleted: () => app.closeTab(path),
                          deleteButtonTooltipMessage: 'Close ${path.split('/').last}',
                        ),
                      );
                    },
                  ),
                ),
              Expanded(
                child: SafeArea(
                  top: false,
                  bottom: false,
                  child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                  child: GlassPanel(
                    padding: EdgeInsets.zero,
                    radius: Radii.lg,
                    blur: 18,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.lg),
                      child: EditorShortcuts(
                        controller: app.controller,
                        tabSize: app.settings.tabSize,
                        autoIndent: app.settings.autoIndent,
                        child: CodeEditor(
                          key: _editorKey,
                          controller: app.controller,
                          document: app.fileName,
                          modules: (app.python['stdlibModules'] as List? ?? const []).whereType<String>(),
                          autoIndent: app.settings.autoIndent,
                          palette: palette,
                          fontSize: app.settings.fontSize,
                          tabSize: app.settings.tabSize,
                          showLineNumbers: app.settings.lineNumbers,
                          errors: app.errors,
                          onCursorMoved: (cursor) => setState(() => _cursor = cursor),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              CompletionBar(controller: app.controller),
              _StatusStrip(cursor: _cursor),
              _ErrorBadge(
                count: app.errorCount,
                warnings: app.warningCount,
                first: app.firstError,
                failure: app.lintFailure,
                onTap: () => _showProblems(context, app),
              ),
              GlassPanel(
                radius: Radii.lg,
                blur: 20,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    SymbolBar(
                      controller: app.controller,
                      tabSize: app.settings.tabSize,
                      onFormat: () async {
                        await app.formatCurrent();
                        _toast(context, 'Formatted with autopep8');
                      },
                      onFind: () => _showFind(context, app),
                      onUndo: () => app.controller.undo(),
                      onRedo: () => app.controller.redo(),
                    ),
                    SizedBox(height: 6),
                  ],
                ),
              ),
              SizedBox(height: MediaQuery.of(context).padding.bottom + 6),
            ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 56),
        child: RunFab(onPressed: () => _run(context, app)),
      ),
    );
  }

  Future<void> _run(BuildContext context, AppState app) async {
    await app.saveNow();
    if (!context.mounted) return;
    final code = app.controller.text;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RunScreen(code: code, fileName: app.fileName),
      ),
    );
  }

  void _showProblems(BuildContext context, AppState app) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _ProblemsSheet(
        errors: app.errors,
        onPreview: (problem, sheetContext) => _previewFix(context, sheetContext, app, problem),
        onJump: (problem) {
          Navigator.of(context).pop();
          _editorKey.currentState?.jumpToLine(problem.line, column: problem.col);
        },
      ),
    );
  }

  void _showFind(BuildContext context, AppState app) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FindReplaceSheet(editor: app.controller),
    );
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }
}

/// "1 problem", "2 problems" - the app should never say "1 problems".
String _plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

class _Header extends StatelessWidget {
  const _Header({required this.onMenu, required this.onRun, required this.onErrors});

  final VoidCallback onMenu;
  final VoidCallback onRun;
  final VoidCallback onErrors;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final errors = app.errorCount;
    final warnings = app.warningCount;
    final summary = warnings == 0
        ? _plural(errors, 'problem')
        : '${_plural(errors, 'error')} · ${_plural(warnings, 'warning')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
      child: Row(
        children: [
          IconButton(
            onPressed: onMenu,
            icon: const Icon(Icons.menu_rounded, color: Colors.white),
            tooltip: 'Menu',
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        app.fileName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (app.dirty)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Colors.white70,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                Text(
                  app.booted
                      ? 'Python ${app.python['version'] ?? ''} · $summary'
                      : 'starting the interpreter…',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11.5,
                    color: Color(0xFF8B8F95),
                  ),
                ),
              ],
            ),
          ),
          _ProblemsChip(errors: errors, warnings: warnings, onTap: onErrors),
          const SizedBox(width: 4),
          IconButton(
            onPressed: onRun,
            icon: const Icon(Icons.play_arrow_rounded, color: Colors.white),
            tooltip: 'Run',
          ),
        ],
      ),
    );
  }
}

/// Errors as a quiet outline on the black bar: a red dot only when something
/// is actually wrong, never a coloured fill.
class _ProblemsChip extends StatelessWidget {
  const _ProblemsChip({required this.errors, required this.warnings, required this.onTap});

  final int errors;
  final int warnings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '${_plural(errors, 'error')}, ${_plural(warnings, 'warning')}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.pill),
          onTap: onTap,
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.pill),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (errors > 0) _count(Icons.error_outline_rounded, errors, const Color(0xFFE8A6A0)),
              if (errors > 0 && warnings > 0) const SizedBox(width: 7),
              if (warnings > 0) _count(Icons.warning_amber_rounded, warnings, const Color(0xFFFFCA75)),
              if (errors == 0 && warnings == 0)
                const Text('ok', style: TextStyle(fontSize: 11.5, color: Colors.white70)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _count(IconData icon, int count, Color color) => Row(children: [
    Icon(icon, size: 12, color: color),
    const SizedBox(width: 3),
    Text('$count', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
  ]);
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({required this.cursor});

  final TextCursor cursor;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
      child: Row(
        children: [
          Text(
            'Ln ${cursor.line}, Col ${cursor.column}',
            style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11.5, color: c.inkSoft),
          ),
          const SizedBox(width: 12),
          Text(
            'Spaces: ${app.settings.tabSize}',
            style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11.5, color: c.inkSoft),
          ),
          const Spacer(),
          if (app.linting)
            Text(
              'linting…',
              style: TextStyle(fontFamily: 'Inter', fontSize: 11.5, color: c.inkSoft),
            ),
        ],
      ),
    );
  }
}

/// Errors as a circle above the button bar: the count inside, the line and the
/// reason beside it, so a broken script says what is wrong without a tap.
class _ErrorBadge extends StatelessWidget {
  const _ErrorBadge({
    required this.count,
    required this.warnings,
    required this.first,
    required this.failure,
    required this.onTap,
  });

  final int count;
  final int warnings;
  final LintError? first;
  final String? failure;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final bad = count > 0;
    final line = first?.line;
    final reason = failure != null
        ? 'linter failed: $failure'
        : (first == null
            ? 'no errors'
            : 'Line $line · ${first!.message}');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Row(
          children: [
            _circle(context, count, bad ? c.danger : c.inkFaint, 'error'),
            if (warnings > 0) ...[
              const SizedBox(width: 5),
              _circle(context, warnings, c.warn, 'warning'),
            ],
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                reason,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11.5,
                  color: failure != null ? c.inkSoft : (bad ? c.danger : (warnings > 0 ? c.warn : c.inkSoft)),
                ),
              ),
            ),
            if (bad || warnings > 0 || failure != null)
              Icon(Icons.chevron_right_rounded, size: 18, color: c.inkFaint),
          ],
        ),
      ),
    );
  }
  Widget _circle(BuildContext context, int count, Color color, String kind) => Tooltip(
    message: _plural(count, kind),
    child: Container(
      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color, width: 1.4)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (count > 0) ...[
          Icon(kind == 'warning' ? Icons.warning_amber_rounded : Icons.error_outline_rounded, size: 12, color: color),
          const SizedBox(width: 2),
        ],
        Text('$count', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color)),
      ]),
    ),
  );
}

class _FindReplaceSheet extends StatefulWidget {
  const _FindReplaceSheet({required this.editor});
  final CodeTextController editor;

  @override
  State<_FindReplaceSheet> createState() => _FindReplaceSheetState();
}

class _FindReplaceSheetState extends State<_FindReplaceSheet> {
  final _find = TextEditingController();
  final _replacement = TextEditingController();
  String? _status;

  void _next() {
    final query = _find.text;
    if (query.isEmpty) return;
    final value = widget.editor.value;
    var index = value.text.indexOf(query, value.selection.end.clamp(0, value.text.length).toInt());
    if (index < 0) index = value.text.indexOf(query);
    if (index < 0) {
      setState(() => _status = 'No matches.');
      return;
    }
    widget.editor.selection = TextSelection(baseOffset: index, extentOffset: index + query.length);
    FocusScope.of(context).unfocus();
    Navigator.pop(context);
  }

  void _replaceAll() {
    final query = _find.text;
    if (query.isEmpty) return;
    final editor = widget.editor;
    final matches = query.allMatches(editor.text).length;
    if (matches > 0) {
      final newText = editor.text.replaceAll(query, _replacement.text);
      editor.breakGroup();
      editor.value = TextEditingValue(text: newText, selection: const TextSelection.collapsed(offset: 0));
      editor.breakGroup();
    }
    setState(() => _status = matches == 0 ? 'No matches.' : 'Replaced $matches ${matches == 1 ? 'match' : 'matches'}.');
  }

  @override
  void dispose() {
    _find.dispose();
    _replacement.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Find and replace', style: Theme.of(context).textTheme.titleLarge),
      TextField(controller: _find, autofocus: true, decoration: const InputDecoration(labelText: 'Find'), onSubmitted: (_) => _next()),
      TextField(controller: _replacement, decoration: const InputDecoration(labelText: 'Replace with')),
      if (_status != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_status!)),
      const SizedBox(height: 12),
      Wrap(spacing: 8, children: [
        OutlinedButton(onPressed: _next, child: const Text('Find next')),
        FilledButton(onPressed: _replaceAll, child: const Text('Replace all')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
      ]),
    ]),
  );
}

Future<void> _previewFix(BuildContext context, BuildContext sheetContext, AppState app, LintError problem) async {
  final edit = problem.fix;
  final previous = app.controller.value;
  final file = app.fileName;
  if (edit == null || app.lintedFile != file || app.lintedSource != previous.text) {
    Navigator.pop(sheetContext);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The code changed. Wait for the Problems list to refresh.')));
    return;
  }
  final lines = previous.text.split('\n');
  final index = problem.line - 1;
  if (index < 0 || index >= lines.length || lines[index] != edit.before) return;
  final apply = await showDialog<bool>(context: sheetContext, builder: (ctx) => AlertDialog(
    title: Text('Preview fix for line ${problem.line}'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Before'),
      SelectableText(edit.before, style: const TextStyle(fontFamily: 'JetBrainsMono')),
      const SizedBox(height: 12),
      const Text('After'),
      SelectableText(edit.after ?? '(remove this line)', style: const TextStyle(fontFamily: 'JetBrainsMono')),
    ])),
    actions: [
      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        const Text('Edits code. Review before applying.', style: TextStyle(fontSize: 11)),
        const SizedBox(height: 6),
        Row(mainAxisSize: MainAxisSize.min, children: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          const SizedBox(width: 8),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Fix')),
        ]),
      ]),
    ],
  ));
  if (apply != true || !context.mounted || !sheetContext.mounted) return;
  if (app.fileName != file || app.controller.text != previous.text) return;
  if (edit.after == null) {
    lines.removeAt(index);
  } else {
    lines[index] = edit.after!;
  }
  final updated = lines.join('\n');
  final lineStart = lines.take(index).fold<int>(0, (offset, line) => offset + line.length + 1);
  // The quick fix is one step on the editor's own history, so its Undo is the
  // same undo the toolbar and Ctrl+Z run.
  app.controller.breakGroup();
  app.controller.value = TextEditingValue(
    text: updated,
    selection: TextSelection.collapsed(offset: (lineStart + (edit.after?.length ?? 0)).clamp(0, updated.length).toInt()),
  );
  app.controller.breakGroup();
  Navigator.pop(sheetContext);
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: const Text('Fix applied'),
    duration: const Duration(seconds: 12),
    action: SnackBarAction(label: 'Undo', onPressed: () {
      if (app.fileName == file && app.controller.text == updated) {
        app.controller.undo();
        messenger.showSnackBar(const SnackBar(content: Text('Fix undone')));
      } else {
        messenger.showSnackBar(const SnackBar(content: Text('The file changed since the fix. No code was overwritten.')));
      }
    }),
  ));
}

class _ProblemsSheet extends StatelessWidget {
  const _ProblemsSheet({required this.errors, required this.onJump, required this.onPreview});

  final List<LintError> errors;
  final ValueChanged<LintError> onJump;
  final void Function(LintError, BuildContext) onPreview;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.3,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scroll) => Container(
        margin: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.xl),
          border: Border.all(color: c.line),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                children: [
                  Text(
                    'Problems',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _plural(errors.length, 'problem'),
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: c.inkFaint,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: c.inkSoft),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: c.line),
            Expanded(
              child: errors.isEmpty
                  ? Center(
                      child: Text(
                        'No problems found.',
                        style: TextStyle(fontFamily: 'Inter', color: c.inkFaint),
                      ),
                    )
                  : ListView.separated(
                      controller: scroll,
                      itemCount: errors.length,
                      separatorBuilder: (_, __) => Divider(height: 1, color: c.line),
                      itemBuilder: (context, index) {
                        final e = errors[index];
                        return ListTile(
                          onTap: () => onJump(e),
                          trailing: e.fix == null ? null : IconButton(
                            tooltip: 'Preview fix for line ${e.line}',
                            onPressed: () => onPreview(e, context),
                            icon: const Icon(Icons.build_outlined, size: 19),
                          ),
                          leading: Icon(
                            e.isError ? Icons.error_outline_rounded : Icons.warning_amber_rounded,
                            color: e.isError ? c.danger : c.warn,
                            size: 20,
                          ),
                          title: Text(
                            e.message,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13.5,
                              color: c.ink,
                            ),
                          ),
                          subtitle: Text(
                            'Line ${e.line}, Col ${e.col + 1} · ${e.code}',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11,
                              color: c.inkFaint,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppDrawer extends StatelessWidget {
  const _AppDrawer({required this.scaffoldKey, required this.editorKey, required this.onFind});

  final GlobalKey<ScaffoldState> scaffoldKey;
  final GlobalKey<CodeEditorState> editorKey;
  final VoidCallback onFind;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);

    void close() => scaffoldKey.currentState?.closeDrawer();

    Widget item(IconData icon, String label, VoidCallback onTap, {String? trailing}) {
      return ListTile(
        onTap: () {
          close();
          onTap();
        },
        leading: Icon(icon, color: c.inkSoft, size: 20),
        title: Text(
          label,
          style: TextStyle(fontFamily: 'Inter', fontSize: 14, color: c.ink),
        ),
        trailing: trailing == null
            ? null
            : Text(
                trailing,
                style: TextStyle(fontFamily: 'Inter', fontSize: 11, color: c.inkFaint),
              ),
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
      );
    }

    Widget section(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 10.5,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w700,
              color: c.inkFaint,
            ),
          ),
        );

    return Drawer(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [c.surface, c.bgAlt],
          ),
          border: Border(right: BorderSide(color: c.line)),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: c.ink,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.code_rounded, color: c.surface, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Pyra',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: c.ink,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      app.fileName,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 12.5,
                        color: c.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Python ${app.python['version'] ?? '…'} · ${app.python['platform'] ?? ''}',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11,
                        color: c.inkFaint,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(color: c.line),
              section('Run'),
              item(Icons.play_circle_outline_rounded, 'Interpreter', () async {
                await app.saveNow();
                if (!context.mounted) return;
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => RunScreen(code: app.controller.text, fileName: app.fileName),
                ));
              }),
              item(Icons.terminal_rounded, 'Console (REPL)', () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ReplScreen()),
                );
              }),
              section('Files'),
              item(Icons.folder_open_rounded, 'Scripts', () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const FilesScreen()),
                );
              }, trailing: '${app.files.length}'),
              section('Packages'),
              item(Icons.inventory_2_outlined, 'PyPI packages', () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PackagesScreen()),
                );
              }),
              section('Automation'),
              item(Icons.hub_outlined, 'MCP server', () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const McpScreen()),
                );
              }),
              section('Tools'),
              item(Icons.auto_fix_high_rounded, 'Format with autopep8', () async {
                await app.formatCurrent();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Formatted'), duration: Duration(seconds: 2)),
                );
              }),
              item(Icons.playlist_play_rounded, 'Run selection', () {
                final selection = app.controller.selection;
                if (!selection.isValid || selection.isCollapsed) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Select some code first'), duration: Duration(seconds: 2)));
                  return;
                }
                final code = selection.textInside(app.controller.text);
                if (code.trim().isEmpty) return;
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => RunScreen(code: code, fileName: '${app.fileName} (selection)'),
                ));
              }),
              item(Icons.search_rounded, 'Find and replace', onFind),
              item(Icons.rule_rounded, 'Problems', () {
                showModalBottomSheet(
                  context: context,
                  backgroundColor: Colors.transparent,
                  isScrollControlled: true,
                  builder: (_) => _ProblemsSheet(
                    errors: app.errors,
                    onPreview: (problem, sheetContext) => _previewFix(context, sheetContext, app, problem),
                    onJump: (problem) {
                      Navigator.of(context).pop();
                      editorKey.currentState?.jumpToLine(problem.line, column: problem.col);
                    },
                  ),
                );
              }),
              item(Icons.tune_rounded, 'Settings', () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
              }),
              item(Icons.info_outline_rounded, 'About Pyra', () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AboutScreen()),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
