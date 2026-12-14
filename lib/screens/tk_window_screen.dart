import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../glass.dart';
import '../python.dart';
import '../theme.dart';

/// A widget in the Tk layer's tree.
class TkNode {
  TkNode({
    required this.id,
    required this.kind,
    this.parent = 0,
    Map<String, dynamic>? opts,
  }) : opts = opts ?? {};

  final int id;
  String kind;
  int parent;
  Map<String, dynamic> opts;
  final List<int> children = [];
  String manager = '';
  Map<String, dynamic> geometry = {};
  String value = '';
  List<dynamic> items = const [];
  List<dynamic> canvas = const [];
}

/// The Tk window.
///
/// Tk itself needs X11 or an SDL/AGG port to draw, neither of which fits in one
/// Flutter app, so the Python `tkinter` module in this app renders through this
/// page instead: same API, same widget names, same geometry managers, drawn
/// with the app's own calm widgets.
class TkWindowScreen extends StatefulWidget {
  const TkWindowScreen({super.key, this.title = 'Tk'});

  final String title;

  @override
  State<TkWindowScreen> createState() => _TkWindowScreenState();
}

class _TkWindowScreenState extends State<TkWindowScreen> {
  final Map<int, TkNode> _nodes = {};
  final List<int> _roots = [];
  StreamSubscription<RunEvent>? _sub;
  String _windowTitle = 'Tk';
  String? _message;

  @override
  void initState() {
    super.initState();
    _sub = Pyra.events.listen(_onEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) => Pyra.tkResend());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _onEvent(RunEvent event) {
    if (event.type != 'tk') return;
    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(event.text) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final op = (payload['op'] ?? '').toString();
    final id = (payload['id'] as num?)?.toInt() ?? 0;
    setState(() {
      switch (op) {
        case 'window':
          final opts = payload['opts'] as Map<String, dynamic>? ?? const {};
          _windowTitle = (opts['title'] ?? 'Tk').toString();
          final parent = (payload['parent'] as num?)?.toInt() ?? 0;
          final node = TkNode(
            id: id,
            kind: (payload['parent'] == null) ? 'Tk' : 'Toplevel',
            parent: parent,
            opts: Map<String, dynamic>.from(opts),
          );
          _nodes[id] = node;
          if (parent == 0) {
            _roots.add(id);
          } else {
            _nodes[parent]?.children.add(id);
          }
          break;
        case 'widget':
          final node = TkNode(
            id: id,
            kind: (payload['kind'] ?? 'Widget').toString(),
            parent: (payload['parent'] as num?)?.toInt() ?? 0,
            opts: Map<String, dynamic>.from(
                payload['opts'] as Map<String, dynamic>? ?? const {}),
          );
          _nodes[id] = node;
          if (node.parent != 0) {
            final parent = _nodes[node.parent];
            if (parent != null && !parent.children.contains(id)) {
              parent.children.add(id);
            }
          } else if (!_roots.contains(id)) {
            _roots.add(id);
          }
          break;
        case 'config':
          _nodes[id]?.opts.addAll(
              Map<String, dynamic>.from(payload['opts'] as Map? ?? const {}));
          break;
        case 'geometry':
          final node = _nodes[id];
          if (node != null) {
            node.manager = (payload['manager'] ?? '').toString();
            node.geometry =
                Map<String, dynamic>.from(payload['opts'] as Map? ?? const {});
          }
          break;
        case 'value':
          _nodes[id]?.value = (payload['value'] ?? '').toString();
          break;
        case 'items':
          _nodes[id]?.items = payload['items'] as List<dynamic>? ?? const [];
          break;
        case 'canvas':
          _nodes[id]?.canvas = payload['items'] as List<dynamic>? ?? const [];
          break;
        case 'destroy':
          _remove(id);
          break;
        case 'messagebox':
          _message = '${payload['title']}: ${payload['message']}';
          break;
        case 'close':
          if (mounted) Navigator.of(context).maybePop();
          break;
      }
    });
  }

  void _remove(int id) {
    final node = _nodes.remove(id);
    if (node == null) return;
    for (final child in List<int>.from(node.children)) {
      _remove(child);
    }
    _nodes[node.parent]?.children.remove(id);
    _roots.remove(id);
  }

  void _sendEvent(int id, String name, [Map<String, dynamic>? extra]) {
    final payload = <String, dynamic>{'id': id, 'name': name, ...?extra};
    Pyra.tkEvent(jsonEncode(payload));
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final root = _roots.isEmpty ? null : _nodes[_roots.first];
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
                        icon: const Icon(Icons.arrow_back_rounded,
                            color: Colors.white),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _windowTitle,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const Text(
                              'tkinter · live',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 11,
                                color: Color(0xFF8B8F95),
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
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: GlassPanel(
                      padding: const EdgeInsets.all(14),
                      radius: Radii.lg,
                      fill: true,
                      child: root == null
                          ? Center(
                              child: Text(
                                'Waiting for the script to build a window…',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12.5,
                                  color: c.inkFaint,
                                ),
                              ),
                            )
                          : SingleChildScrollView(
                              child: _buildNode(root),
                            ),
                    ),
                  ),
                ),
              ),
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _message!,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            color: c.inkSoft,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _message = null),
                        child: Text('Dismiss',
                            style: TextStyle(color: c.ink, fontSize: 12)),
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

  Widget _buildNode(TkNode node) {
    final children = node.children
        .where((id) => _nodes.containsKey(id))
        .map((id) => _nodes[id]!)
        .toList();
    switch (node.kind) {
      case 'Tk':
      case 'Toplevel':
      case 'Frame':
        return _layout(node, children);
      case 'Label':
        return _label(node);
      case 'Button':
        return _button(node);
      case 'Entry':
        return _entry(node);
      case 'Text':
        return _text(node);
      case 'Listbox':
        return _listbox(node);
      case 'Checkbutton':
      case 'Radiobutton':
        return _check(node);
      case 'Canvas':
        return _canvas(node);
      default:
        return _layout(node, children);
    }
  }

  Widget _layout(TkNode node, List<TkNode> children) {
    final c = AppColors.of(context);
    final container = Container(
      padding: const EdgeInsets.all(2),
      decoration: node.kind == 'Frame'
          ? BoxDecoration(
              border: Border.all(color: c.line),
              borderRadius: BorderRadius.circular(10),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final child in children)
            Padding(
              padding: _pad(child),
              child: child.manager == 'place'
                  ? SizedBox(height: 40, child: _buildNode(child))
                  : _buildNode(child),
            ),
        ],
      ),
    );
    return container;
  }

  EdgeInsets _pad(TkNode node) {
    final padx = (node.geometry['padx'] as num?)?.toDouble() ?? 0;
    final pady = (node.geometry['pady'] as num?)?.toDouble() ?? 0;
    return EdgeInsets.symmetric(horizontal: padx, vertical: pady == 0 ? 3 : pady);
  }

  Widget _label(TkNode node) {
    final c = AppColors.of(context);
    final text = (node.opts['text'] ?? '').toString();
    final size = (node.opts['font'] is String) ? 13.0 : 13.0;
    return Align(
      alignment: _align(node),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: size,
          color: c.ink,
          fontWeight: (node.opts['font'] ?? '').toString().contains('bold')
              ? FontWeight.w700
              : FontWeight.w400,
        ),
      ),
    );
  }

  Alignment _align(TkNode node) {
    final anchor = (node.opts['anchor'] ?? '').toString();
    if (anchor == 'w') return Alignment.centerLeft;
    if (anchor == 'e') return Alignment.centerRight;
    return Alignment.center;
  }

  Widget _button(TkNode node) {
    final c = AppColors.of(context);
    return SizedBox(
      height: 40,
      child: FilledButton(
        onPressed: () => _sendEvent(node.id, 'click'),
        style: FilledButton.styleFrom(
          backgroundColor: c.ink,
          foregroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: Text(
          (node.opts['text'] ?? 'Button').toString(),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _entry(TkNode node) {
    final c = AppColors.of(context);
    final controller = TextEditingController(text: node.value);
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: TextField(
        controller: controller,
        style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 13, color: c.ink),
        decoration: const InputDecoration(
          isDense: true,
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: 12),
        ),
        onChanged: (value) {
          node.value = value;
          _sendEvent(node.id, 'change', {'value': value});
        },
        onSubmitted: (value) => _sendEvent(node.id, 'return', {'value': value}),
      ),
    );
  }

  Widget _text(TkNode node) {
    final c = AppColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 90),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      padding: const EdgeInsets.all(10),
      child: SelectableText(
        node.value,
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 12.5,
          height: 1.5,
          color: c.ink,
        ),
      ),
    );
  }

  Widget _listbox(TkNode node) {
    final c = AppColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < node.items.length; i++)
            InkWell(
              onTap: () => _sendEvent(node.id, 'select', {'value': i}),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Text(
                  '${node.items[i]}',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 12.5,
                    color: c.ink,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _check(TkNode node) {
    final c = AppColors.of(context);
    final text = (node.opts['text'] ?? '').toString();
    return InkWell(
      onTap: () => _sendEvent(node.id, 'click'),
      child: Row(
        children: [
          Icon(
            node.kind == 'Radiobutton'
                ? Icons.radio_button_unchecked_rounded
                : Icons.check_box_outline_blank_rounded,
            size: 18,
            color: c.inkSoft,
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: c.ink),
          ),
        ],
      ),
    );
  }

  Widget _canvas(TkNode node) {
    final c = AppColors.of(context);
    final width = (node.opts['width'] as num?)?.toDouble() ?? 260;
    final height = (node.opts['height'] as num?)?.toDouble() ?? 180;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      child: CustomPaint(
        size: Size(width, height),
        painter: _TkCanvasPainter(node.canvas, c.ink, c.surfaceAlt),
      ),
    );
  }
}

class _TkCanvasPainter extends CustomPainter {
  _TkCanvasPainter(this.items, this.ink, this.fill);

  final List<dynamic> items;
  final Color ink;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final solid = Paint()..color = fill;
    for (final raw in items) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      double n(String key, [double fallback = 0]) =>
          (item[key] as num?)?.toDouble() ?? fallback;
      switch (item['kind']) {
        case 'rect':
          final rect = Rect.fromLTRB(n('x1'), n('y1'), n('x2'), n('y2'));
          canvas.drawRect(rect, solid);
          canvas.drawRect(rect, stroke);
          break;
        case 'oval':
          final rect = Rect.fromLTRB(n('x1'), n('y1'), n('x2'), n('y2'));
          canvas.drawOval(rect, solid);
          canvas.drawOval(rect, stroke);
          break;
        case 'line':
          final coords = (item['coords'] as List<dynamic>? ?? const [])
              .map((v) => (v as num).toDouble())
              .toList();
          final path = Path();
          for (var i = 0; i + 1 < coords.length; i += 2) {
            if (i == 0) {
              path.moveTo(coords[0], coords[1]);
            } else {
              path.lineTo(coords[i], coords[i + 1]);
            }
          }
          canvas.drawPath(path, stroke);
          break;
        case 'text':
          final painter = TextPainter(
            text: TextSpan(
              text: (item['text'] ?? '').toString(),
              style: TextStyle(color: ink, fontSize: 12, fontFamily: 'Inter'),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          painter.paint(canvas, Offset(n('x'), n('y')));
          break;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TkCanvasPainter old) => old.items != items;
}
