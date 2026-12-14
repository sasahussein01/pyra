import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../python.dart';

/// MCP over a relay.
///
/// The phone sits behind carrier NAT, so nothing can dial into it. Instead the
/// app holds a pairing code and polls a public relay (ntfy.sh) over ordinary
/// HTTPS for JSON-RPC requests, then publishes JSON-RPC responses back to the
/// other topic. Both sides only need plain HTTPS request/response: the app
/// polls, the client posts and polls. The pairing code is the secret: it names
/// the two topics.
///
/// The methods are MCP's: initialize, tools/list, tools/call. The transport is
/// the relay, which is what makes it work from a machine with no fixed address
/// and no inbound listener.
class McpService extends ChangeNotifier {
  McpService._();
  static final McpService instance = McpService._();

  static const _relay = 'https://ntfy.sh';

  String code = '';
  bool running = false;
  int handled = 0;
  String? lastMethod;
  DateTime? lastRequestAt;
  String? lastError;
  final List<String> activity = [];
  final Map<String, String> _logs = {};

  Timer? _timer;
  String _since = 'all';
  bool _busy = false;
  StreamSubscription<RunEvent>? _events;
  final Map<String, List<String>> _collectors = {};

  /// Topics are derived from a hash of the code, so watching the relay traffic
  /// never reveals the code itself.
  String get commandTopic => 'pyra-${_hash(code)}-c';
  String get resultTopic => 'pyra-${_hash(code)}-r';

  static String _hash(String value) =>
      sha256.convert(utf8.encode(value)).toString().substring(0, 12);

  /// HMAC-SHA256 of the body, keyed by the pairing code. A stranger who finds
  /// the topic can watch, but cannot drive.
  String sign(String body) =>
      Hmac(sha256, utf8.encode(code)).convert(utf8.encode(body)).toString();

  bool _verify(String body, String signature) {
    final expected = sign(body);
    if (expected.length != signature.length) return false;
    var diff = 0;
    for (var i = 0; i < expected.length; i++) {
      diff |= expected.codeUnitAt(i) ^ signature.codeUnitAt(i);
    }
    return diff == 0;
  }

  int rejected = 0;

  void _reject(String why) {
    rejected++;
    _note('rejected: $why');
    notifyListeners();
  }

  /// A compact code he can paste anywhere: it carries both topics.
  String get pairingCode => 'PYRA1-$code';

  static String generateCode() {
    const alphabet = 'abcdefghijkmnpqrstuvwxyz23456789';
    final random = Random();
    return List.generate(12, (_) => alphabet[random.nextInt(alphabet.length)]).join();
  }

  void configure(String value) {
    code = value;
    notifyListeners();
  }

  Future<void> start() async {
    if (running) return;
    if (code.isEmpty) code = generateCode();
    running = true;
    _since = 'all';
    _events ??= Pyra.events.listen(_onEvent);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 1400), (_) => _poll());
    _note('listening on $commandTopic');
    notifyListeners();
  }

  void stop() {
    running = false;
    _timer?.cancel();
    _timer = null;
    _note('stopped');
    notifyListeners();
  }

  void _note(String line) {
    activity.insert(0, '${DateTime.now().toIso8601String().substring(11, 19)}  $line');
    if (activity.length > 40) activity.removeLast();
  }

  Future<void> _poll() async {
    if (_busy || !running) return;
    _busy = true;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client
          .getUrl(Uri.parse('$_relay/$commandTopic/json?poll=1&since=$_since'));
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      for (final line in const LineSplitter().convert(body)) {
        if (line.trim().isEmpty) continue;
        final Map<String, dynamic> event;
        try {
          event = jsonDecode(line) as Map<String, dynamic>;
        } catch (_) {
          continue;
        }
        final id = event['id'];
        if (id is String) _since = id;
        if (event['event'] != 'message') continue;
        final message = event['message'];
        if (message is String && message.isNotEmpty) {
          await _handle(message);
        }
      }
    } catch (e) {
      lastError = '$e';
    } finally {
      client.close(force: true);
      _busy = false;
    }
  }

  Future<void> _publish(Map<String, dynamic> payload) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final body = jsonEncode(payload);
      final request = await client.postUrl(Uri.parse('$_relay/$resultTopic'));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'body': body, 'sig': sign(body)}));
      final response = await request.close();
      await response.drain<void>();
    } catch (e) {
      lastError = '$e';
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _handle(String raw) async {
    Map<String, dynamic> envelope;
    try {
      envelope = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      _reject('not an envelope');
      return;
    }
    final body = envelope['body'];
    final sig = envelope['sig'];
    if (body is! String || sig is! String) {
      _reject('unsigned request');
      return;
    }
    if (!_verify(body, sig)) {
      _reject('bad signature');
      return;
    }
    Map<String, dynamic> request;
    try {
      request = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      _reject('bad json body');
      return;
    }
    final id = request['id'];
    final method = (request['method'] ?? '').toString();
    final params = request['params'] as Map<String, dynamic>? ?? const {};
    lastMethod = method;
    lastRequestAt = DateTime.now();
    handled++;
    _note('$method');
    notifyListeners();
    try {
      final result = await _dispatch(method, params);
      await _publish({'jsonrpc': '2.0', 'id': id, 'result': result});
    } catch (e) {
      await _publish({
        'jsonrpc': '2.0',
        'id': id,
        'error': {'code': -32603, 'message': '$e'},
      });
    }
  }

  Future<Map<String, dynamic>> _dispatch(
      String method, Map<String, dynamic> params) async {
    switch (method) {
      case 'initialize':
        return {
          'protocolVersion': '2025-06-18',
          'serverInfo': {'name': 'pyra', 'version': '1.0.0'},
          'capabilities': {'tools': {}},
          'transport': {'kind': 'relay', 'poll': 'ntfy.sh'},
        };
      case 'tools/list':
        return {'tools': _tools};
      case 'tools/call':
        final name = (params['name'] ?? '').toString();
        final args = params['arguments'] as Map<String, dynamic>? ?? const {};
        final value = await _callTool(name, args);
        return {
          'content': [
            {'type': 'text', 'text': value}
          ],
          'isError': false,
        };
      case 'ping':
        return {'ok': true};
      default:
        throw UnsupportedError('unknown method $method');
    }
  }

  static List<String> get tools =>
      _tools.map((t) => (t['name'] as String)).toList(growable: false);

  static const List<Map<String, dynamic>> _tools = [
    {
      'name': 'files_list',
      'description': 'List the Python scripts stored in the app.',
      'inputSchema': {'type': 'object', 'properties': {}},
    },
    {
      'name': 'file_read',
      'description': 'Read a script by name.',
      'inputSchema': {
        'type': 'object',
        'properties': {'name': {'type': 'string'}},
        'required': ['name'],
      },
    },
    {
      'name': 'file_write',
      'description': 'Create or overwrite a script.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
          'content': {'type': 'string'},
        },
        'required': ['name', 'content'],
      },
    },
    {
      'name': 'file_delete',
      'description': 'Delete a script.',
      'inputSchema': {
        'type': 'object',
        'properties': {'name': {'type': 'string'}},
        'required': ['name'],
      },
    },
    {
      'name': 'editor_open',
      'description': 'Open a script in the editor and return its text.',
      'inputSchema': {
        'type': 'object',
        'properties': {'name': {'type': 'string'}},
        'required': ['name'],
      },
    },
    {
      'name': 'editor_state',
      'description': 'The file currently open in the editor, with its text.',
      'inputSchema': {'type': 'object', 'properties': {}},
    },
    {
      'name': 'run_code',
      'description': 'Run Python in the app and return the log when it exits.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'code': {'type': 'string'},
          'name': {'type': 'string'},
          'timeout_seconds': {'type': 'number'},
        },
        'required': ['code'],
      },
    },
    {
      'name': 'run_stop',
      'description': 'Stop the run that is currently executing.',
      'inputSchema': {'type': 'object', 'properties': {}},
    },
    {
      'name': 'run_log',
      'description': 'The log of the most recent run.',
      'inputSchema': {'type': 'object', 'properties': {}},
    },
    {
      'name': 'python_eval',
      'description': 'Evaluate one Python expression in the console namespace.',
      'inputSchema': {
        'type': 'object',
        'properties': {'code': {'type': 'string'}},
        'required': ['code'],
      },
    },
    {
      'name': 'packages_list',
      'description': 'Installed Python packages and versions.',
      'inputSchema': {'type': 'object', 'properties': {}},
    },
    {
      'name': 'packages_install',
      'description': 'Install a pure-Python package from PyPI into the app.',
      'inputSchema': {
        'type': 'object',
        'properties': {'name': {'type': 'string'}},
        'required': ['name'],
      },
    },
  ];

  String _activeRun = '';
  String _lastLog = '';

  Future<String> _callTool(String name, Map<String, dynamic> args) async {
    switch (name) {
      case 'files_list':
        final files = await Pyra.files();
        return files.map((f) => '${f.name} (${f.size} bytes)').join('\n');
      case 'file_read':
        return await Pyra.readFile((args['name'] ?? '').toString());
      case 'file_write':
        await Pyra.writeFile(
          (args['name'] ?? '').toString(),
          (args['content'] ?? '').toString(),
        );
        return 'written';
      case 'file_delete':
        await Pyra.deleteFile((args['name'] ?? '').toString());
        return 'deleted';
      case 'editor_open':
        final text = await Pyra.readFile((args['name'] ?? '').toString());
        _openRequest = (args['name'] ?? '').toString();
        return text;
      case 'editor_state':
        return _openRequest.isEmpty ? '(no file opened by the agent)' : _openRequest;
      case 'run_code':
        return await _run(
          (args['code'] ?? '').toString(),
          (args['name'] ?? 'mcp_run.py').toString(),
          ((args['timeout_seconds'] as num?)?.toInt() ?? 60),
        );
      case 'run_stop':
        if (_activeRun.isEmpty) return 'nothing running';
        await Pyra.stop(_activeRun);
        return 'stop requested';
      case 'run_log':
        return _lastLog;
      case 'python_eval':
        return await Pyra.repl((args['code'] ?? '').toString());
      case 'packages_list':
        final list = await Pyra.installed();
        return list.map((p) => '${p.name}==${p.version}').join('\n');
      case 'packages_install':
        final runId = 'mcp-pip-${DateTime.now().microsecondsSinceEpoch}';
        final raw = await Pyra.install((args['name'] ?? '').toString(), runId);
        return raw;
      default:
        throw UnsupportedError('unknown tool $name');
    }
  }

  String _openRequest = '';
  String get openRequest => _openRequest;

  Future<String> _run(String code, String name, int timeoutSeconds) async {
    final runId = 'mcp-${DateTime.now().microsecondsSinceEpoch}';
    _activeRun = runId;
    _logs[runId] = '';
    final done = Completer<int>();
    _collectors[runId] = <String>[];
    _onExit[runId] = done;
    await Pyra.run(runId: runId, code: code, name: name);
    final status = await done.future.timeout(
      Duration(seconds: timeoutSeconds),
      onTimeout: () {
        Pyra.stop(runId);
        return -1;
      },
    );
    final log = _logs[runId] ?? '';
    _lastLog = log;
    _activeRun = '';
    return 'exit $status\n$log';
  }

  final Map<String, Completer<int>> _onExit = {};

  void _onEvent(RunEvent event) {
    if (event.type == 'output') {
      _logs[event.runId] = (_logs[event.runId] ?? '') + event.text;
      _lastLog = _logs[event.runId] ?? '';
    } else if (event.type == 'exit') {
      _onExit.remove(event.runId)?.complete(
            (event.data?['status'] as num?)?.toInt() ?? 0,
          );
    }
  }
}
