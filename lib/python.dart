import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

/// One problem the linter found.
class LintError {
  const LintError({
    required this.line,
    required this.col,
    required this.endCol,
    required this.message,
    required this.code,
    required this.severity,
    this.fix,
  });

  final int line; // 1-based
  final int col; // 0-based
  final int endCol;
  final String message;
  final String code;
  final String severity;
  final LintEdit? fix;

  bool get isError => severity == 'error';

  factory LintError.fromJson(Map<String, dynamic> json) => LintError(
        line: (json['line'] as num?)?.toInt() ?? 1,
        col: (json['col'] as num?)?.toInt() ?? 0,
        endCol: (json['endCol'] as num?)?.toInt() ?? 0,
        message: (json['message'] ?? '').toString(),
        code: (json['code'] ?? '').toString(),
        severity: (json['severity'] ?? 'error').toString(),
        fix: json['fix'] is Map<String, dynamic> ? LintEdit.fromJson(json['fix'] as Map<String, dynamic>) : null,
      );
}

class LintEdit {
  const LintEdit(this.before, this.after);
  final String before;
  final String? after; // null means delete the line.

  factory LintEdit.fromJson(Map<String, dynamic> json) =>
      LintEdit(json['before'] as String, json['after'] as String?);
}

/// Anything the runtime pushes at the app while it works.
class RunEvent {
  const RunEvent({
    required this.type,
    required this.runId,
    this.stream = '',
    this.text = '',
    this.data,
  });

  final String type;
  final String runId;
  final String stream;
  final String text;
  final Map<String, dynamic>? data;

  factory RunEvent.fromMap(Map<dynamic, dynamic> map) {
    Map<String, dynamic>? data;
    final raw = map['data'];
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {}
    }
    return RunEvent(
      type: (map['type'] ?? '').toString(),
      runId: (map['runId'] ?? '').toString(),
      stream: (map['stream'] ?? '').toString(),
      text: (map['text'] ?? '').toString(),
      data: data,
    );
  }
}

class ScriptFile {
  const ScriptFile({required this.name, required this.size, required this.modified, this.directory = false});

  final String name;
  final int size;
  final int modified;
  final bool directory;
  String get leaf => name.split('/').last;

  factory ScriptFile.fromMap(Map<dynamic, dynamic> map) => ScriptFile(
        name: (map['name'] ?? '').toString(),
        size: (map['size'] as num?)?.toInt() ?? 0,
        modified: (map['modified'] as num?)?.toInt() ?? 0,
        directory: map['directory'] == true,
      );
}

class InstalledPackage {
  const InstalledPackage({
    required this.name,
    required this.version,
    required this.runtime,
  });

  final String name;
  final String version;
  final bool runtime;

  factory InstalledPackage.fromMap(Map<dynamic, dynamic> map) => InstalledPackage(
        name: (map['name'] ?? '').toString(),
        version: (map['version'] ?? '').toString(),
        runtime: map['runtime'] == true,
      );
}

class PypiPackage {
  const PypiPackage({
    required this.name,
    required this.version,
    required this.summary,
    required this.pure,
    required this.size,
  });

  final String name;
  final String version;
  final String summary;
  final bool pure;
  final int size;

  factory PypiPackage.fromJson(Map<String, dynamic> json) => PypiPackage(
        name: (json['name'] ?? '').toString(),
        version: (json['version'] ?? '').toString(),
        summary: (json['summary'] ?? '').toString(),
        pure: json['pure'] == true,
        size: (json['size'] as num?)?.toInt() ?? 0,
      );
}

/// Every call into the embedded CPython goes through here.
class Pyra {
  static const MethodChannel _method = MethodChannel('pyra/python');
  static const EventChannel _events = EventChannel('pyra/events');

  static Stream<RunEvent> get events => _events
      .receiveBroadcastStream()
      .map((event) => RunEvent.fromMap(event as Map));

  static Future<String> describe() async =>
      (await _method.invokeMethod<String>('ready')) ?? '{}';

  static Future<void> run({
    required String runId,
    required String code,
    required String name,
  }) =>
      _method.invokeMethod('run', {'runId': runId, 'code': code, 'name': name});

  static Future<void> stop(String runId) =>
      _method.invokeMethod('stop', {'runId': runId});

  static Future<void> sendInput(String runId, String text) =>
      _method.invokeMethod('input', {'runId': runId, 'text': text});

  static Future<List<String>> moduleExports(String name) async {
    final raw = await _method.invokeMethod<String>('moduleExports', {'name': name});
    return (jsonDecode(raw ?? '[]') as List).whereType<String>().toList();
  }

  static Future<List<LintError>> lint(String code, String name) async {
    final raw = await _method.invokeMethod<String>('lint', {'code': code, 'name': name});
    final list = jsonDecode(raw ?? '[]');
    if (list is! List) return const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(LintError.fromJson)
        .toList(growable: false);
  }

  static Future<String> format(String code) async =>
      (await _method.invokeMethod<String>('format', {'code': code})) ?? code;

  static Future<String> repl(String code) async =>
      (await _method.invokeMethod<String>('repl', {'code': code})) ?? '';

  static Future<void> replReset() => _method.invokeMethod('replReset');

  static Future<List<ScriptFile>> files() async {
    final raw = await _method.invokeMethod<List<dynamic>>('files');
    return (raw ?? const [])
        .whereType<Map>()
        .map(ScriptFile.fromMap)
        .toList(growable: false);
  }

  static Future<Map<dynamic, dynamic>?> importScript() => _method.invokeMethod<Map>('importScript');

  static Future<bool?> exportScript(String name, String content) =>
      _method.invokeMethod<bool>('exportScript', {'name': name, 'content': content});

  static Future<List<ScriptFile>> browseFiles(String folder) async {
    final raw = await _method.invokeMethod<List<dynamic>>('browseFiles', {'folder': folder});
    return (raw ?? const []).whereType<Map>().map(ScriptFile.fromMap).toList();
  }

  static Future<void> createFolder(String name) async {
    await _method.invokeMethod<bool>('createFolder', {'name': name});
  }

  static Future<void> createFile(String name, String content) async {
    await _method.invokeMethod<bool>('createFile', {'name': name, 'content': content});
  }

  static Future<void> duplicateFile(String from, String to) async {
    await _method.invokeMethod<bool>('duplicateFile', {'from': from, 'to': to});
  }

  static Future<String> readFile(String name) async =>
      (await _method.invokeMethod<String>('readFile', {'name': name})) ?? '';

  static Future<void> writeFile(String name, String content) =>
      _method.invokeMethod('writeFile', {'name': name, 'content': content});

  static Future<void> deleteFile(String name) =>
      _method.invokeMethod('deleteFile', {'name': name});

  static Future<bool> renameFile(String from, String to) async =>
      (await _method.invokeMethod<bool>('renameFile', {'from': from, 'to': to})) ?? false;

  static Future<List<InstalledPackage>> installed() async {
    final raw = await _method.invokeMethod<String>('installed');
    final list = jsonDecode(raw ?? '[]');
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map(InstalledPackage.fromMap)
        .toList(growable: false);
  }

  static Future<PypiPackage?> pypiInfo(String name) async {
    final raw = await _method.invokeMethod<String>('pypiInfo', {'name': name});
    final json = jsonDecode(raw ?? '{}');
    if (json is Map<String, dynamic> && json['error'] == null) {
      return PypiPackage.fromJson(json);
    }
    return null;
  }

  static Future<String> install(String name, String runId) async =>
      (await _method.invokeMethod<String>('install', {'name': name, 'runId': runId})) ?? '{}';

  static Future<void> uninstall(String name) =>
      _method.invokeMethod('uninstall', {'name': name});

  static Future<void> tkEvent(String payload) =>
      _method.invokeMethod('tkEvent', {'payload': payload});

  static Future<void> tkResend() => _method.invokeMethod('tkResend');

  static const _tk = MethodChannel('pyra/tk');

  /// Which renderer draws tkinter windows: real Tk, or the app's own.
  static Future<bool> tkRenderer() async =>
      (await _tk.invokeMethod<bool>('get')) ?? false;

  static Future<bool> setTkRenderer(bool on) async =>
      (await _tk.invokeMethod<bool>('set', on)) ?? on;

  /// "Tk", "starting" or "App" - what is drawing right now.
  static Future<String> tkRendererState() async =>
      (await _tk.invokeMethod<String>('which')) ?? 'App';

  static Future<String> initialScreen() async =>
      (await _method.invokeMethod<String>('initialScreen')) ?? '';

  static Future<String> mcpCodeArg() async =>
      (await _method.invokeMethod<String>('mcpCode')) ?? '';

  static Future<String> sheetArg() async =>
      (await _method.invokeMethod<String>('sheetArg')) ?? '';

  static Future<String> initialFile() async =>
      (await _method.invokeMethod<String>('initialFile')) ?? '';

  static Future<String> demoArg() async =>
      (await _method.invokeMethod<String>('demoArg')) ?? '';

  static Future<String> settingsJson() async =>
      (await _method.invokeMethod<String>('settings')) ?? '{}';

  static Future<void> saveSettings(String json) =>
      _method.invokeMethod('saveSettings', {'json': json});

  static Future<String> selftest() async =>
      (await _method.invokeMethod<String>('selftest')) ?? '{}';
}
