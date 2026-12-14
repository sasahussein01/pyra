import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'editor/code_editor.dart';
import 'glass.dart';
import 'python.dart';
import 'screens/files_screen.dart';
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
    _state.boot().then((_) => _openRequestedScreen());
  }

  /// CI (and a share intent later) can ask for a screen by name.
  Future<void> _openRequestedScreen() async {
    final screen = await Pyra.initialScreen();
    final nav = _nav.currentState;
    if (screen.isEmpty || nav == null) return;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final route = switch (screen) {
      'packages' => MaterialPageRoute<void>(builder: (_) => const PackagesScreen()),
      'settings' => MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
      'about' => MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
      'selftest' => MaterialPageRoute<void>(
          builder: (_) => const AboutScreen(autoRun: true)),
      'repl' => MaterialPageRoute<void>(builder: (_) => const ReplScreen()),
      'files' => MaterialPageRoute<void>(builder: (_) => const FilesScreen()),
      'console' => MaterialPageRoute<void>(
          builder: (_) => RunScreen(
                code: _state.controller.text,
                fileName: _state.fileName,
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
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final palette = EditorPalette.byId(app.settings.editorTheme);

    return Scaffold(
      key: _scaffold,
      backgroundColor: Colors.transparent,
      drawer: _AppDrawer(scaffoldKey: _scaffold, editorKey: _editorKey),
      body: AuroraBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _Header(
                onMenu: () => _scaffold.currentState?.openDrawer(),
                onRun: () => _run(context, app),
                onErrors: () => _showProblems(context, app),
              ),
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
                        child: CodeEditor(
                          key: _editorKey,
                          controller: app.controller,
                          palette: palette,
                          fontSize: app.settings.fontSize,
                          showLineNumbers: app.settings.lineNumbers,
                          errors: app.errors,
                          onCursorMoved: (cursor) => setState(() => _cursor = cursor),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _StatusStrip(cursor: _cursor, onErrors: () => _showProblems(context, app)),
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
                      onUndo: () => _undoRedo(app, undo: true),
                      onRedo: () => _undoRedo(app, undo: false),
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
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 56),
        child: RunFab(onPressed: () => _run(context, app)),
      ),
    );
  }

  void _undoRedo(AppState app, {required bool undo}) {
    final value = app.controller.value;
    // Flutter keeps the platform undo stack for TextField; without a handle
    // here, fall back to the last recorded snapshot.
    final history = _UndoHistory.instance;
    history.push(value.text);
    final restored = undo ? history.undo(value.text) : history.redo(value.text);
    if (restored != null) {
      app.controller.value = TextEditingValue(
        text: restored,
        selection: TextSelection.collapsed(offset: restored.length),
      );
    }
    HapticFeedback.selectionClick();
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
        onJump: (line) {
          Navigator.of(context).pop();
          _editorKey.currentState?.jumpToLine(line);
        },
      ),
    );
  }

  void _showFind(BuildContext context, AppState app) {
    final controller = TextEditingController();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        final c = AppColors.of(context);
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.lg),
              border: Border.all(color: c.line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    autofocus: true,
                    style: TextStyle(color: c.ink, fontFamily: 'Inter'),
                    decoration: InputDecoration(
                      hintText: 'Find in file',
                      hintStyle: TextStyle(color: c.inkFaint),
                      border: InputBorder.none,
                    ),
                    onSubmitted: (value) {
                      final index = app.controller.text.indexOf(value);
                      if (index >= 0) {
                        app.controller.selection = TextSelection(
                          baseOffset: index,
                          extentOffset: index + value.length,
                        );
                      }
                      Navigator.of(sheetContext).pop();
                    },
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.search_rounded, color: c.primary),
                  onPressed: () {
                    final value = controller.text;
                    final index = app.controller.text.indexOf(value);
                    if (index >= 0) {
                      app.controller.selection = TextSelection(
                        baseOffset: index,
                        extentOffset: index + value.length,
                      );
                    }
                    Navigator.of(sheetContext).pop();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }
}

class _UndoHistory {
  _UndoHistory._();
  static final _UndoHistory instance = _UndoHistory._();
  final List<String> _past = [];
  final List<String> _future = [];

  void push(String text) {
    if (_past.isEmpty || _past.last != text) _past.add(text);
    if (_past.length > 60) _past.removeAt(0);
    _future.clear();
  }

  String? undo(String current) {
    if (_past.length < 2) return null;
    _past.removeLast();
    _future.add(current);
    return _past.last;
  }

  String? redo(String current) {
    if (_future.isEmpty) return null;
    final next = _future.removeLast();
    _past.add(next);
    return next;
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onMenu, required this.onRun, required this.onErrors});

  final VoidCallback onMenu;
  final VoidCallback onRun;
  final VoidCallback onErrors;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final errors = app.errorCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
      child: Row(
        children: [
          IconButton(
            onPressed: onMenu,
            icon: Icon(Icons.menu_rounded, color: c.ink),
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
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                    ),
                    if (app.dirty)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: c.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                Text(
                  app.booted
                      ? 'Python ${app.python['version'] ?? ''} · ${app.errors.length} problems'
                      : 'starting the interpreter…',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11.5,
                    color: c.inkFaint,
                  ),
                ),
              ],
            ),
          ),
          StatusPill(
            label: errors == 0 ? 'no errors' : '$errors ${errors == 1 ? "error" : "errors"}',
            color: errors == 0 ? c.success : c.danger,
            icon: errors == 0 ? Icons.check_circle_rounded : Icons.error_rounded,
            onTap: onErrors,
          ),
          const SizedBox(width: 6),
          IconButton(
            onPressed: onRun,
            icon: Icon(Icons.terminal_rounded, color: c.ink),
            tooltip: 'Run',
          ),
        ],
      ),
    );
  }
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({required this.cursor, required this.onErrors});

  final TextCursor cursor;
  final VoidCallback onErrors;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final warnings = app.warningCount;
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
          if (warnings > 0)
            GestureDetector(
              onTap: onErrors,
              child: Text(
                '$warnings warnings',
                style: TextStyle(fontFamily: 'Inter', fontSize: 11.5, color: c.warn),
              ),
            ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: onErrors,
            child: Text(
              app.linting ? 'linting…' : '${app.errors.length} problems',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: app.errorCount > 0 ? c.danger : c.inkSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProblemsSheet extends StatelessWidget {
  const _ProblemsSheet({required this.errors, required this.onJump});

  final List<LintError> errors;
  final ValueChanged<int> onJump;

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
                    '${errors.length}',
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
                          onTap: () => onJump(e.line),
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
  const _AppDrawer({required this.scaffoldKey, required this.editorKey});

  final GlobalKey<ScaffoldState> scaffoldKey;
  final GlobalKey<CodeEditorState> editorKey;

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
                            borderRadius: BorderRadius.circular(10),
                            gradient: LinearGradient(
                              colors: [c.primary, Color.lerp(c.primary, Colors.black, 0.25)!],
                            ),
                          ),
                          child: Icon(Icons.code_rounded, color: c.onPrimary, size: 20),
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
              section('Tools'),
              item(Icons.auto_fix_high_rounded, 'Format with autopep8', () async {
                await app.formatCurrent();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Formatted'), duration: Duration(seconds: 2)),
                );
              }),
              item(Icons.rule_rounded, 'Problems', () {
                showModalBottomSheet(
                  context: context,
                  backgroundColor: Colors.transparent,
                  isScrollControlled: true,
                  builder: (_) => _ProblemsSheet(
                    errors: app.errors,
                    onJump: (line) {
                      Navigator.of(context).pop();
                      editorKey.currentState?.jumpToLine(line);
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
