import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../python.dart';
import '../theme.dart';

/// A token the highlighter recognised.
class _Tok {
  const _Tok(this.start, this.end, this.color);
  final int start;
  final int end;
  final Color color;
}

const _keywords = {
  'False', 'None', 'True', 'and', 'as', 'assert', 'async', 'await', 'break',
  'class', 'continue', 'def', 'del', 'elif', 'else', 'except', 'finally',
  'for', 'from', 'global', 'if', 'import', 'in', 'is', 'lambda', 'nonlocal',
  'not', 'or', 'pass', 'raise', 'return', 'try', 'while', 'with', 'yield',
  'match', 'case', 'self', 'cls',
};

const _builtins = {
  'abs', 'all', 'any', 'ascii', 'bin', 'bool', 'bytearray', 'bytes',
  'callable', 'chr', 'classmethod', 'compile', 'complex', 'dict', 'dir',
  'divmod', 'enumerate', 'eval', 'exec', 'filter', 'float', 'format',
  'frozenset', 'getattr', 'globals', 'hasattr', 'hash', 'help', 'hex', 'id',
  'input', 'int', 'isinstance', 'issubclass', 'iter', 'len', 'list', 'locals',
  'map', 'max', 'memoryview', 'min', 'next', 'object', 'oct', 'open', 'ord',
  'pow', 'print', 'property', 'range', 'repr', 'reversed', 'round', 'set',
  'setattr', 'slice', 'sorted', 'staticmethod', 'str', 'sum', 'super', 'tuple',
  'type', 'vars', 'zip', 'Exception', 'ValueError', 'TypeError', 'KeyError',
  'IndexError', 'RuntimeError', 'StopIteration', 'AttributeError',
  'ImportError', 'ZeroDivisionError', 'NotImplementedError', 'OSError',
  'FileNotFoundError', 'SystemExit', 'KeyboardInterrupt', 'BaseException',
  'math', 'random', 'time', 'json', 'os', 'sys', 're', 'numpy', 'pandas',
  'matplotlib', 'tkinter', 'requests', 'PIL',
};

Color _bracketColor(EditorPalette p, int depth) =>
    [p.function, p.klass, p.string][depth % 3];

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

bool _isIdentStart(int c) =>
    (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F ||
    (c >= 0xC0 && c <= 0x2FFF);

bool _isIdentPart(int c) => _isIdentStart(c) || _isDigit(c);

/// Turns Python source into coloured runs. Written by hand instead of pulled
/// from a grammar package so the same pass can also place error underlines.
List<_Tok> tokenizePython(String source, EditorPalette p) {
  final out = <_Tok>[];
  final n = source.length;
  var i = 0;
  var lastWord = '';
  var lineHasContent = false;
  var _depth = 0;

  while (i < n) {
    final c = source.codeUnitAt(i);

    if (c == 0x0A) {
      lineHasContent = false;
      lastWord = '';
      i++;
      continue;
    }
    if (c == 0x20 || c == 0x09 || c == 0x0D) {
      i++;
      continue;
    }

    // comment
    if (c == 0x23) {
      var j = source.indexOf('\n', i);
      if (j < 0) j = n;
      out.add(_Tok(i, j, p.comment));
      i = j;
      continue;
    }

    // decorator
    if (c == 0x40 && !lineHasContent) {
      var j = source.indexOf('\n', i);
      if (j < 0) j = n;
      out.add(_Tok(i, j, p.decorator));
      i = j;
      continue;
    }

    // strings, including triple-quoted and prefixes
    if (c == 0x22 || c == 0x27) {
      final q = source[i];
      final triple = i + 2 < n && source[i + 1] == q && source[i + 2] == q;
      final close = triple ? '$q$q$q' : q;
      var j = source.indexOf(close, i + close.length);
      j = j < 0 ? n : j + close.length;
      out.add(_Tok(i, j, p.string));
      lineHasContent = true;
      i = j;
      continue;
    }
    if ((c == 0x72 || c == 0x62 || c == 0x66 || c == 0x52 || c == 0x42 || c == 0x46 || c == 0x75) &&
        i + 1 < n &&
        (source.codeUnitAt(i + 1) == 0x22 || source.codeUnitAt(i + 1) == 0x27)) {
      final q = source[i + 1];
      final triple = i + 3 < n && source[i + 2] == q && source[i + 3] == q;
      final close = triple ? '$q$q$q' : q;
      var j = source.indexOf(close, i + 1 + close.length);
      j = j < 0 ? n : j + close.length;
      out.add(_Tok(i, j, p.string));
      lineHasContent = true;
      i = j;
      continue;
    }

    // numbers
    if (_isDigit(c)) {
      var j = i;
      while (j < n &&
          (_isIdentPart(source.codeUnitAt(j)) ||
              source.codeUnitAt(j) == 0x2E ||
              source.codeUnitAt(j) == 0x65 ||
              source.codeUnitAt(j) == 0x78)) {
        if (source.codeUnitAt(j) == 0x2E && j + 1 < n && source.codeUnitAt(j + 1) == 0x2E) break;
        j++;
      }
      out.add(_Tok(i, j, p.number));
      lineHasContent = true;
      i = j;
      continue;
    }

    // identifiers
    if (_isIdentStart(c)) {
      var j = i;
      while (j < n && _isIdentPart(source.codeUnitAt(j))) {
        j++;
      }
      final word = source.substring(i, j);
      Color? color;
      if (_keywords.contains(word)) {
        color = (word == 'self' || word == 'cls') ? p.selfName : p.keyword;
      } else if (word == 'True' || word == 'False' || word == 'None') {
        color = p.number;
      } else if (lastWord == 'def') {
        color = p.function;
      } else if (lastWord == 'class') {
        color = p.klass;
      } else if (_builtins.contains(word)) {
        color = p.builtin;
      }
      if (color != null) out.add(_Tok(i, j, color));
      lastWord = word;
      lineHasContent = true;
      i = j;
      continue;
    }

    // brackets are coloured by nesting depth so long expressions stay
    // readable without adding any chrome
    if ('([{'.contains(source[i])) {
      out.add(_Tok(i, i + 1, _bracketColor(p, _depth)));
      _depth++;
      lineHasContent = true;
      i++;
      continue;
    }
    if (')]}'.contains(source[i])) {
      _depth = math.max(0, _depth - 1);
      out.add(_Tok(i, i + 1, _bracketColor(p, _depth)));
      lineHasContent = true;
      i++;
      continue;
    }

    // everything else is punctuation; colour the meaningful operators
    if ('=+-*/%<>!&|^~:'.contains(source[i])) {
      out.add(_Tok(i, i + 1, p.operator));
      lineHasContent = true;
    } else {
      lineHasContent = true;
    }
    i++;
  }
  return out;
}

/// Builds the rich text for the editor: syntax colours plus a wavy red
/// underline over every character the linter flagged.
TextSpan buildCodeSpan({
  required String text,
  required EditorPalette palette,
  required List<LintError> errors,
  required TextStyle base,
}) {
  final tokens = tokenizePython(text, palette);
  final n = text.length;

  // line start offsets, for turning line/col into character ranges
  final lineStarts = <int>[0];
  for (var i = 0; i < n; i++) {
    if (text.codeUnitAt(i) == 0x0A) lineStarts.add(i + 1);
  }

  final ranges = <(int, int, int)>[];
  for (final e in errors) {
    if (e.line < 1 || e.line > lineStarts.length || e.severity == 'info') continue;
    final lineStart = lineStarts[e.line - 1];
    // Python points a syntax error at the column after the last character, and
    // sometimes past the line entirely; keep the underline on that line.
    final lineEnd = e.line < lineStarts.length
        ? lineStarts[e.line] - 1
        : n;
    var start = (lineStart + e.col).clamp(lineStart, lineEnd).toInt();
    var end = (lineStart + (e.endCol > e.col ? e.endCol : e.col + 1))
        .clamp(lineStart, lineEnd)
        .toInt();
    if (start >= lineEnd && lineEnd > lineStart) start = lineEnd - 1;
    if (end <= start) end = (start + 1).clamp(start, lineEnd).toInt();
    if (start >= n || end <= start) continue;
    ranges.add((start, end, e.isError ? 2 : 1));
  }
  ranges.sort((a, b) => a.$1.compareTo(b.$1));

  int severityAt(int offset) {
    var severity = 0;
    for (final (start, end, level) in ranges) {
      if (start > offset) break;
      if (offset < end) severity = math.max(severity, level);
      if (severity == 2) break;
    }
    return severity;
  }

  // Walk tokens, filling the gaps with the plain text colour, and split any
  // run that crosses an error boundary.
  final pieces = <(int, int, Color, int)>[];
  var cursor = 0;
  void emit(int start, int end, Color color) {
    if (end <= start) return;
    var s = start;
    while (s < end) {
      final flagged = severityAt(s);
      var e = s + 1;
      while (e < end && severityAt(e) == flagged) {
        e++;
      }
      pieces.add((s, e, color, flagged));
      s = e;
    }
  }

  for (final t in tokens) {
    if (t.start > cursor) emit(cursor, t.start, palette.text);
    emit(t.start, t.end, t.color);
    cursor = math.max(cursor, t.end);
  }
  if (cursor < n) emit(cursor, n, palette.text);

  final spans = <TextSpan>[];
  for (final piece in pieces) {
    spans.add(TextSpan(
      text: text.substring(piece.$1, piece.$2),
      style: TextStyle(
        color: piece.$3,
        decoration: piece.$4 != 0 ? TextDecoration.underline : TextDecoration.none,
        decorationColor: switch (piece.$4) { 2 => const Color(0xFFFF4D5E), 1 => const Color(0xFFD2922C), _ => null },
        decorationStyle:
            piece.$4 != 0 ? TextDecorationStyle.wavy : TextDecorationStyle.solid,
        decorationThickness: piece.$4 != 0 ? 1.6 : null,
      ),
    ));
  }
  return TextSpan(style: base.copyWith(color: palette.text), children: spans);
}

/// A text controller that paints Python with colour and error underlines.
class CodeTextController extends TextEditingController {
  CodeTextController({super.text});

  EditorPalette palette = EditorPalette.graphite;
  List<LintError> errors = const [];

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    return buildCodeSpan(
      text: text,
      palette: palette,
      errors: errors,
      base: style ?? const TextStyle(),
    );
  }
}

/// The code surface: line numbers, current-line band, syntax colours, error
/// underlines, and a horizontal scroll so long lines never wrap.
class CodeEditor extends StatefulWidget {
  const CodeEditor({
    super.key,
    required this.controller,
    required this.palette,
    required this.fontSize,
    required this.showLineNumbers,
    required this.errors,
    this.tabSize = 4,
    this.onCursorMoved,
  });

  final CodeTextController controller;
  final EditorPalette palette;
  final double fontSize;
  final bool showLineNumbers;
  final List<LintError> errors;
  final int tabSize;
  final ValueChanged<TextCursor>? onCursorMoved;

  @override
  State<CodeEditor> createState() => CodeEditorState();
}

class TextCursor {
  const TextCursor(this.line, this.column);
  final int line;
  final int column;
}

class CodeEditorState extends State<CodeEditor> {
  final ScrollController _textScroll = ScrollController();
  final ScrollController _gutterScroll = ScrollController();
  final FocusNode focusNode = FocusNode();

  double get _lineHeight => widget.fontSize * 1.62;
  static const double _padV = 10;
  static const double _padH = 10;

  @override
  void initState() {
    super.initState();
    _textScroll.addListener(_syncGutter);
    widget.controller.addListener(_reportCursor);
  }

  @override
  void didUpdateWidget(covariant CodeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_reportCursor);
      widget.controller.addListener(_reportCursor);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_reportCursor);
    _textScroll.removeListener(_syncGutter);
    _textScroll.dispose();
    _gutterScroll.dispose();
    focusNode.dispose();
    super.dispose();
  }

  void _syncGutter() {
    if (!_gutterScroll.hasClients) return;
    final max = _gutterScroll.position.maxScrollExtent;
    final target = math.min(_textScroll.offset, max);
    if ((_gutterScroll.offset - target).abs() > 0.5) {
      _gutterScroll.jumpTo(target);
    }
  }

  void _reportCursor() {
    final text = widget.controller.text;
    final offset = widget.controller.selection.baseOffset;
    if (offset < 0) return;
    var line = 1;
    var lastStart = 0;
    for (var i = 0; i < offset && i < text.length; i++) {
      if (text.codeUnitAt(i) == 0x0A) {
        line++;
        lastStart = i + 1;
      }
    }
    widget.onCursorMoved?.call(TextCursor(line, offset - lastStart + 1));
  }

  void _jumpToLine(int line, {int column = 0}) {
    final text = widget.controller.text;
    var offset = 0;
    var current = 1;
    while (current < line && offset < text.length) {
      final next = text.indexOf('\n', offset);
      if (next < 0) break;
      offset = next + 1;
      current++;
    }
    final nextBreak = text.indexOf('\n', offset);
    final end = nextBreak < 0 ? text.length : nextBreak;
    widget.controller.selection = TextSelection.collapsed(
      offset: (offset + column).clamp(offset, end).toInt(),
    );
    final target = (current - 2) * _lineHeight;
    if (_textScroll.hasClients) {
      _textScroll.jumpTo(target.clamp(0, _textScroll.position.maxScrollExtent).toDouble());
    }
    focusNode.requestFocus();
  }

  int get _lineCount => '\n'.allMatches(widget.controller.text).length + 1;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final lineCount = _lineCount;
    final digits = '$lineCount'.length;
    final gutterWidth = widget.showLineNumbers
        ? (26 + digits * (widget.fontSize * 0.62)).clamp(44.0, 90.0)
        : 0.0;

    final errorLines = <int>{
      for (final e in widget.errors)
        if (e.isError) e.line
    };

    final warningLines = <int>{
      for (final e in widget.errors)
        if (e.severity == 'warning') e.line,
    };

    return AnimatedBuilder(
      animation: Listenable.merge([widget.controller, _textScroll]),
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final charW = widget.fontSize * 0.605;
            var longest = 0;
            for (final line in widget.controller.text.split('\n')) {
              if (line.length > longest) longest = line.length;
            }
            final wanted = longest * charW + 120;
            final available = constraints.maxWidth - gutterWidth;
            final contentWidth = math.max(wanted, available);

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.showLineNumbers)
                  SizedBox(
                    width: gutterWidth,
                    height: constraints.maxHeight,
                    child: ColoredBox(
                      color: p.gutterBg,
                      child: SingleChildScrollView(
                        controller: _gutterScroll,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(top: _padV),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var line = 1; line <= lineCount; line++)
                              GestureDetector(
                                onTap: () => _jumpToLine(line),
                                child: SizedBox(
                                  height: _lineHeight,
                                  width: gutterWidth,
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        if (errorLines.contains(line) || warningLines.contains(line))
                                          Container(
                                            width: 5,
                                            height: 5,
                                            margin: const EdgeInsets.only(right: 4),
                                            decoration: BoxDecoration(
                                              color: errorLines.contains(line)
                                                  ? const Color(0xFFFF4D5E)
                                                  : const Color(0xFFD2922C),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        Text(
                                          '$line',
                                          style: TextStyle(
                                            fontFamily: 'JetBrainsMono',
                                            fontSize: widget.fontSize * 0.8,
                                            height: 1.62 / 0.8,
                                            color: p.gutterText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: ClipRect(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: contentWidth,
                        height: constraints.maxHeight,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: ColoredBox(color: p.bg),
                            ),
                            _currentLineBand(constraints.maxHeight, p),
                            Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: _IndentGuides(
                                    text: widget.controller.text,
                                    lineHeight: _lineHeight,
                                    padTop: _padV,
                                    padLeft: _padH,
                                    charWidth: charW,
                                    tabSize: widget.tabSize,
                                    scroll: _textScroll.hasClients
                                        ? _textScroll.offset
                                        : 0,
                                    currentLine: _currentLineIndex(),
                                    color: p.text.withValues(alpha: 0.16),
                                    activeColor: p.text.withValues(alpha: 0.34),
                                  ),
                                ),
                              ),
                            ),
                            TextField(
                              controller: widget.controller,
                              focusNode: focusNode,
                              scrollController: _textScroll,
                              maxLines: null,
                              expands: true,
                              cursorColor: p.function,
                              cursorWidth: 2,
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: widget.fontSize,
                                height: 1.62,
                                color: p.text,
                                letterSpacing: 0,
                              ),
                              strutStyle: StrutStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: widget.fontSize,
                                height: 1.62,
                                forceStrutHeight: true,
                              ),
                              textAlignVertical: TextAlignVertical.top,
                              keyboardType: TextInputType.multiline,
                              textCapitalization: TextCapitalization.none,
                              autocorrect: false,
                              enableSuggestions: false,
                              smartDashesType: SmartDashesType.disabled,
                              smartQuotesType: SmartQuotesType.disabled,
                              decoration: const InputDecoration(
                                isCollapsed: true,
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: _padH,
                                  vertical: _padV,
                                ),
                              ),
                              scrollPadding: const EdgeInsets.all(40),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  int _currentLineIndex() {
    final text = widget.controller.text;
    final offset = widget.controller.selection.baseOffset;
    var line = 0;
    for (var i = 0; i < offset && i < text.length; i++) {
      if (text.codeUnitAt(i) == 0x0A) line++;
    }
    return line;
  }

  Widget _currentLineBand(double maxHeight, EditorPalette p) {
    final text = widget.controller.text;
    final offset = widget.controller.selection.baseOffset;
    var line = 0;
    for (var i = 0; i < offset && i < text.length; i++) {
      if (text.codeUnitAt(i) == 0x0A) line++;
    }
    final scroll = _textScroll.hasClients ? _textScroll.offset : 0.0;
    final top = _padV + line * _lineHeight - scroll;
    if (top < -_lineHeight || top > maxHeight) return const SizedBox.shrink();
    return Positioned(
      top: top,
      left: 0,
      right: 0,
      height: _lineHeight,
      child: IgnorePointer(child: ColoredBox(color: p.lineHighlight)),
    );
  }

  void jumpToLine(int line, {int column = 0}) => _jumpToLine(line, column: column);
}

/// The thin vertical rules that mark each indentation level, so nested blocks
/// read at a glance. The rule for the caret's own block is drawn slightly
/// stronger.
class _IndentGuides extends CustomPainter {
  _IndentGuides({
    required this.text,
    required this.lineHeight,
    required this.padTop,
    required this.padLeft,
    required this.charWidth,
    required this.tabSize,
    required this.scroll,
    required this.currentLine,
    required this.color,
    required this.activeColor,
  });

  final String text;
  final double lineHeight;
  final double padTop;
  final double padLeft;
  final double charWidth;
  final int tabSize;
  final double scroll;
  final int currentLine;
  final Color color;
  final Color activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..strokeWidth = 1;
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final top = padTop + i * lineHeight - scroll;
      if (top + lineHeight < 0) continue;
      if (top > size.height) break;
      final line = lines[i];
      var columns = 0;
      for (var k = 0; k < line.length; k++) {
        final ch = line.codeUnitAt(k);
        if (ch == 0x20) {
          columns++;
        } else if (ch == 0x09) {
          columns += tabSize;
        } else {
          break;
        }
      }
      final levels = columns ~/ tabSize;
      if (levels == 0) continue;
      paint.color = i == currentLine ? activeColor : color;
      for (var level = 1; level <= levels; level++) {
        final x = padLeft + level * tabSize * charWidth - 1;
        canvas.drawLine(Offset(x, top), Offset(x, top + lineHeight), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _IndentGuides old) =>
      old.text != text ||
      old.scroll != scroll ||
      old.currentLine != currentLine ||
      old.lineHeight != lineHeight ||
      old.tabSize != tabSize;
}

/// The row of keys that sits above the keyboard, like a desktop editor's
/// accessory bar. Every key edits the real text, with bracket pairing.
class SymbolBar extends StatelessWidget {
  const SymbolBar({
    super.key,
    required this.controller,
    required this.onFormat,
    required this.onFind,
    required this.onUndo,
    required this.onRedo,
    required this.tabSize,
  });

  final CodeTextController controller;
  final VoidCallback onFormat;
  final VoidCallback onFind;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final int tabSize;

  void _insert(String text, {int caretBack = 0}) {
    final value = controller.value;
    final selection = value.selection;
    if (!selection.isValid) {
      controller.text = value.text + text;
      controller.selection =
          TextSelection.collapsed(offset: controller.text.length - caretBack);
      return;
    }
    final selected = selection.textInside(value.text);
    final newText = value.text.replaceRange(selection.start, selection.end, text);
    controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: selection.start + text.length - caretBack,
      ),
    );
    if (selected.isNotEmpty && text.length == 2) {
      // wrapping a selection: keep it selected inside the new pair
      controller.selection = TextSelection(
        baseOffset: selection.start + 1,
        extentOffset: selection.start + 1 + selected.length,
      );
    }
  }

  void _pair(String open, String close) {
    final value = controller.value;
    final selection = value.selection;
    if (selection.isValid && !selection.isCollapsed) {
      _insert('$open${selection.textInside(value.text)}$close');
    } else {
      _insert('$open$close', caretBack: 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    Widget key(String label, VoidCallback onTap, {IconData? icon, double width = 44}) {
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.sm),
            onTap: onTap,
            child: Container(
              width: width,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.surface.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(Radii.sm),
                border: Border.all(color: c.line.withValues(alpha: 0.9)),
              ),
              child: icon != null
                  ? Icon(icon, size: 18, color: c.inkSoft)
                  : Text(
                      label,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 15,
                        color: c.ink,
                      ),
                    ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        children: [
          key('⇥', () => _insert(' ' * tabSize), width: 44),
          key('#', () => _insert('#')),
          key('(', () => _pair('(', ')')),
          key(')', () => _insert(')')),
          key('[', () => _pair('[', ']')),
          key(']', () => _insert(']')),
          key('{', () => _pair('{', '}')),
          key('}', () => _insert('}')),
          key(':', () => _insert(': ')),
          key('"', () => _pair('"', '"')),
          key("'", () => _pair("'", "'")),
          key('=', () => _insert(' = ')),
          key('+', () => _insert(' + ')),
          key('-', () => _insert(' - ')),
          key('*', () => _insert('*')),
          key('/', () => _insert('/')),
          key('<', () => _insert('<')),
          key('>', () => _insert('>')),
          key('.', () => _insert('.')),
          key('_', () => _insert('_')),
          key(',', () => _insert(', ')),
          key('', onUndo, icon: Icons.undo_rounded),
          key('', onRedo, icon: Icons.redo_rounded),
          key('', onFind, icon: Icons.search_rounded),
          key('', onFormat, icon: Icons.auto_fix_high_rounded),
        ],
      ),
    );
  }
}

/// Keyboard shortcuts that matter in a code editor.
class EditorShortcuts extends StatelessWidget {
  const EditorShortcuts({
    super.key,
    required this.controller,
    required this.tabSize,
    required this.child,
  });

  final CodeTextController controller;
  final int tabSize;
  final Widget child;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final shift = keys.isShiftPressed;
    if (event.logicalKey == LogicalKeyboardKey.tab) {
      final value = controller.value;
      final selection = value.selection;
      if (selection.isValid && !selection.isCollapsed) {
        final start = value.text.lastIndexOf('\n', selection.start) + 1;
        final block = value.text.substring(start, selection.end);
        final indented = block
            .split('\n')
            .map((l) => shift ? l.replaceFirst(RegExp('^ {1,$tabSize}'), '') : ' ' * tabSize + l)
            .join('\n');
        controller.value = value.copyWith(
          text: value.text.replaceRange(start, selection.end, indented),
          selection: TextSelection(
            baseOffset: start,
            extentOffset: start + indented.length,
          ),
        );
      } else {
        controller.value = value.copyWith(
          text: value.text.replaceRange(
            selection.start,
            selection.end,
            ' ' * tabSize,
          ),
          selection: TextSelection.collapsed(
            offset: selection.start + tabSize,
          ),
        );
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter) {
      // keep the indentation, and add a level after a colon
      final value = controller.value;
      final offset = value.selection.baseOffset;
      if (offset < 0) return KeyEventResult.ignored;
      final before = value.text.substring(0, offset);
      final lineStart = before.lastIndexOf('\n') + 1;
      final currentLine = before.substring(lineStart);
      var indent = RegExp(r'^[ \t]*').stringMatch(currentLine) ?? '';
      if (currentLine.trimRight().endsWith(':')) {
        indent += ' ' * tabSize;
      }
      final insertion = '\n$indent';
      controller.value = value.copyWith(
        text: value.text.replaceRange(
          value.selection.start,
          value.selection.end,
          insertion,
        ),
        selection: TextSelection.collapsed(
          offset: value.selection.start + insertion.length,
        ),
      );
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: _onKey,
      child: child,
    );
  }
}
