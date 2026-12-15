import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'editor/code_editor.dart';

import 'python.dart';

class Settings {
  Settings({
    this.editorTheme = 'auto',
    this.fontSize = 14.0,
    this.tabSize = 4,
    this.lineNumbers = true,
    this.lintOnType = true,
    this.formatOnSave = false,
    this.autoIndent = true,
    this.themeMode = 'system',
  });

  String editorTheme;
  double fontSize;
  int tabSize;
  bool lineNumbers;
  bool lintOnType;
  bool formatOnSave;
  bool autoIndent;
  String themeMode;

  Map<String, dynamic> toJson() => {
        'editorTheme': editorTheme,
        'fontSize': fontSize,
        'tabSize': tabSize,
        'lineNumbers': lineNumbers,
        'lintOnType': lintOnType,
        'formatOnSave': formatOnSave,
        'autoIndent': autoIndent,
        'themeMode': themeMode,
      };

  factory Settings.fromJson(Map<String, dynamic> json) => Settings(
        editorTheme: (json['editorTheme'] ?? 'auto').toString(),
        fontSize: (json['fontSize'] as num?)?.toDouble() ?? 14.0,
        tabSize: (json['tabSize'] as num?)?.toInt() ?? 4,
        lineNumbers: json['lineNumbers'] != false,
        lintOnType: json['lintOnType'] != false,
        formatOnSave: json['formatOnSave'] == true,
        autoIndent: json['autoIndent'] != false,
        themeMode: (json['themeMode'] ?? 'system').toString(),
      );

  ThemeMode get mode => switch (themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
}

const kSampleCode = '''# Welcome to Pyra — real Python, running on your phone.
# Press the play button to run this file.

import sys

def greet(name):
    return f"Hello, {name}!"

print(greet("Mostafa"))
print("Python", sys.version.split()[0], "on", sys.platform)

# Everything below is real: numpy, pandas and matplotlib are compiled
# for Android and live inside the app.
try:
    import numpy as np
    a = np.arange(9).reshape(3, 3)
    print("numpy matrix:")
    print(a)
    print("determinant:", round(float(np.linalg.det(a)), 3))
except Exception as exc:
    print("numpy:", exc)
''';

/// Everything the UI reads and writes. One instance, passed down through
/// [AppScope].
class AppState extends ChangeNotifier {
  /// True when real Tk draws tkinter windows instead of the app's renderer.
  bool tkRenderer = false;

  Future<void> loadTkRenderer() async {
    try {
      tkRenderer = await Pyra.tkRenderer();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setTkRenderer(bool on) async {
    tkRenderer = on;
    notifyListeners();
    try {
      await Pyra.setTkRenderer(on);
    } catch (_) {}
  }

  final CodeTextController controller = CodeTextController(text: kSampleCode);

  Settings settings = Settings();
  String fileName = 'main.py';
  bool dirty = false;
  bool booted = false;
  bool linting = false;
  List<LintError> errors = const [];

  /// Why the last lint produced nothing, if it failed. A silent catch here is
  /// how "the errors never appear" stays invisible.
  String? lintFailure;
  List<ScriptFile> files = const [];
  Map<String, dynamic> python = {};

  Timer? _lintTimer;
  Timer? _saveTimer;

  int get errorCount => errors.where((e) => e.isError).length;

  /// The problem the badge names: the first error, else the first warning.
  LintError? get firstError {
    for (final e in errors) {
      if (e.isError) return e;
    }
    return errors.isEmpty ? null : errors.first;
  }
  int get warningCount => errors.where((e) => e.severity == 'warning').length;

  Future<void> boot() async {
    try {
      final raw = await Pyra.settingsJson();
      if (raw.trim().isNotEmpty) {
        settings = Settings.fromJson(jsonDecode(raw));
      }
    } catch (_) {}
    notifyListeners();

    controller.addListener(_onTextChanged);

    try {
      files = await Pyra.files();
      final asked = await Pyra.initialFile();
      if (files.isNotEmpty) {
        final name = asked.isNotEmpty && files.any((f) => f.name == asked)
            ? asked
            : files.first.name;
        final text = await Pyra.readFile(name);
        if (text.isNotEmpty) {
          fileName = name;
          controller.text = text;
          dirty = false;
        }
      } else {
        await Pyra.writeFile(fileName, kSampleCode);
        files = await Pyra.files();
      }
    } catch (_) {}

    notifyListeners();
    _scheduleLint(immediate: true);

    // Starting CPython takes a moment; do it after the first frame.
    try {
      python = jsonDecode(await Pyra.describe());
    } catch (e) {
      python = {'version': 'unavailable', 'error': '$e'};
    }
    booted = true;
    notifyListeners();
  }

  void _onTextChanged() {
    if (!dirty) {
      dirty = true;
      notifyListeners();
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 900), _save);
    if (settings.lintOnType) _scheduleLint();
  }

  void _scheduleLint({bool immediate = false}) {
    _lintTimer?.cancel();
    _lintTimer = Timer(
      Duration(milliseconds: immediate ? 60 : 520),
      () async {
        linting = true;
        notifyListeners();
        try {
          final found = await Pyra.lint(controller.text, fileName);
          errors = found;
          lintFailure = null;
        } catch (e) {
          errors = const [];
          lintFailure = '$e';
        }
        linting = false;
        notifyListeners();
      },
    );
  }

  Future<void> _save() async {
    try {
      await Pyra.writeFile(fileName, controller.text);
      dirty = false;
      files = await Pyra.files();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> saveNow() async {
    _saveTimer?.cancel();
    await _save();
  }

  Future<void> openFile(String name) async {
    await saveNow();
    final text = await Pyra.readFile(name);
    fileName = name;
    controller.text = text.isEmpty ? '' : text;
    dirty = false;
    notifyListeners();
    _scheduleLint(immediate: true);
  }

  Future<void> newFile(String name) async {
    await saveNow();
    final safe = name.endsWith('.py') ? name : '$name.py';
    await Pyra.writeFile(safe, '# $safe\n\n');
    files = await Pyra.files();
    await openFile(safe);
  }

  Future<void> deleteFile(String name) async {
    await Pyra.deleteFile(name);
    files = await Pyra.files();
    if (files.isNotEmpty) {
      await openFile(files.first.name);
    } else {
      fileName = 'main.py';
      controller.text = '';
      await Pyra.writeFile(fileName, '');
      files = await Pyra.files();
    }
    notifyListeners();
  }

  Future<void> formatCurrent() async {
    try {
      final formatted = await Pyra.format(controller.text);
      if (formatted.trim().isNotEmpty) {
        final selection = controller.selection;
        controller.text = formatted;
        controller.selection = TextSelection.collapsed(
          offset: selection.baseOffset.clamp(0, formatted.length),
        );
      }
    } catch (_) {}
  }

  void updateSettings(void Function(Settings s) change) {
    change(settings);
    Pyra.saveSettings(jsonEncode(settings.toJson()));
    notifyListeners();
    _scheduleLint(immediate: true);
  }

  @override
  void dispose() {
    _lintTimer?.cancel();
    _saveTimer?.cancel();
    controller.dispose();
    super.dispose();
  }
}

/// Passes the single [AppState] down the tree.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AppScope>()!
      .notifier!;
}
