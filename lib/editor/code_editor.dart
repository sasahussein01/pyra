import 'dart:async';
import 'dart:convert';
import 'dart:io';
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
  int caret = -1,
}) {
  final tokens = tokenizePython(text, palette);
  final n = text.length;

  const open = {'(': ')', '[': ']', '{': '}'};
  final stack = <(String, int)>[];
  final pairs = <int, int>{};
  if (caret >= 0) {
    for (final token in tokens) {
      if (token.end - token.start != 1) continue;
      final symbol = text[token.start];
      if (open.containsKey(symbol)) {
        stack.add((symbol, token.start));
      } else if (open.containsValue(symbol)) {
        if (stack.isEmpty || open[stack.last.$1] != symbol) {
          stack.clear();
        } else {
          final other = stack.removeLast().$2;
          pairs[other] = token.start;
          pairs[token.start] = other;
        }
      }
    }
  }
  final anchor = pairs.containsKey(caret) ? caret : caret - 1;
  final otherBracket = pairs[anchor];
  bool bracketAt(int position) => otherBracket != null && (position == anchor || position == otherBracket);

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
  final pieces = <(int, int, Color, int, bool)>[];
  var cursor = 0;
  void emit(int start, int end, Color color) {
    if (end <= start) return;
    var s = start;
    while (s < end) {
      final flagged = severityAt(s);
      final bracket = bracketAt(s);
      var e = s + 1;
      while (e < end && severityAt(e) == flagged && bracketAt(e) == bracket) {
        e++;
      }
      pieces.add((s, e, color, flagged, bracket));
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
        backgroundColor: piece.$5 ? palette.text.withValues(alpha: 0.14) : null,
        fontWeight: piece.$5 ? FontWeight.w700 : null,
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

/// One point in a document's history: its text and where the caret was.
class _EditorSnapshot {
  const _EditorSnapshot(this.text, this.selection);
  final String text;
  final TextSelection selection;
}

/// A text controller that paints Python with colour and error underlines, and
/// keeps the undo history for the document it holds.
///
/// One stack covers everything: typing, paste, a symbol bar insert, a
/// completion, a quick fix, a replace-all and a format. Edits from the
/// keyboard are grouped by a short pause; an edit the editor makes itself is
/// ended on its own, so one undo takes back the whole insertion instead of
/// peeling it off a character at a time.
class CodeTextController extends TextEditingController {
  CodeTextController({super.text});

  static const Duration _groupPause = Duration(milliseconds: 700);
  static const int _historyLimit = 200;

  final List<_EditorSnapshot> _past = [];
  final List<_EditorSnapshot> _future = [];
  _EditorSnapshot? _pending;
  Timer? _groupTimer;
  bool _applying = false;

  /// Bumped whenever the history changes, so the toolbar can enable itself.
  final ValueNotifier<int> historyRevision = ValueNotifier<int>(0);

  EditorPalette palette = EditorPalette.graphite;
  List<LintError> errors = const [];

  bool get canUndo => _past.isNotEmpty || _pending != null;
  bool get canRedo => _future.isNotEmpty;

  @override
  set value(TextEditingValue newValue) {
    final before = super.value;
    super.value = newValue;
    if (_applying || newValue.text == before.text) return;
    _pending ??= _EditorSnapshot(before.text, before.selection);
    _groupTimer?.cancel();
    _groupTimer = Timer(_groupPause, breakGroup);
  }

  /// Ends the current group. Call it before and after an edit the editor makes
  /// itself, so that edit becomes one undo step.
  void breakGroup() {
    _groupTimer?.cancel();
    _groupTimer = null;
    final pending = _pending;
    _pending = null;
    if (pending == null) return;
    _past.add(pending);
    if (_past.length > _historyLimit) _past.removeAt(0);
    _future.clear();
    historyRevision.value++;
  }

  /// Forgets the history, for when the controller starts holding another file.
  void clearHistory() {
    _groupTimer?.cancel();
    _groupTimer = null;
    _pending = null;
    _past.clear();
    _future.clear();
    historyRevision.value++;
  }

  void undo() {
    breakGroup();
    if (_past.isEmpty) return;
    _future.add(_EditorSnapshot(text, selection));
    _apply(_past.removeLast());
    historyRevision.value++;
  }

  void redo() {
    if (_future.isEmpty) return;
    _past.add(_EditorSnapshot(text, selection));
    _apply(_future.removeLast());
    historyRevision.value++;
  }

  void _apply(_EditorSnapshot snapshot) {
    _applying = true;
    try {
      super.value = TextEditingValue(text: snapshot.text, selection: snapshot.selection);
    } finally {
      _applying = false;
    }
  }

  @override
  void dispose() {
    _groupTimer?.cancel();
    historyRevision.dispose();
    super.dispose();
  }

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
      caret: selection.isCollapsed ? selection.baseOffset : -1,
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
    required this.document,
    this.autoIndent = true,
    this.modules = const [],
    required this.errors,
    this.tabSize = 4,
    this.onCursorMoved,
  });

  final CodeTextController controller;
  final EditorPalette palette;
  final double fontSize;
  final bool showLineNumbers;
  final String document;
  final Iterable<String> modules;
  final bool autoIndent;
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
  final ScrollController _horizontal = ScrollController();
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
    _horizontal.dispose();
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
      animation: Listenable.merge([widget.controller, _textScroll, _horizontal, focusNode]),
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

            return Stack(children: [Row(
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
                      controller: _horizontal,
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
                              key: ValueKey(widget.document),
                              inputFormatters: [_CodeInputFormatter(widget.tabSize, widget.autoIndent)],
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
            ),
            if (focusNode.hasFocus)
              _ImportPopup(controller: widget.controller, modules: widget.modules,
                lineHeight: _lineHeight, charWidth: charW, gutter: gutterWidth + _padH,
                topPadding: _padV, verticalOffset: _textScroll.hasClients ? _textScroll.offset : 0,
                horizontalOffset: _horizontal.hasClients ? _horizontal.offset : 0,
                width: constraints.maxWidth, height: constraints.maxHeight),
            ]);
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
    controller.breakGroup();
    if (!selection.isValid) {
      controller.text = value.text + text;
      controller.selection =
          TextSelection.collapsed(offset: controller.text.length - caretBack);
      controller.breakGroup();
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
    controller.breakGroup();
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
      child: Row(
        children: [
          // Undo and redo stay put while the symbol strip scrolls: on a phone
          // there is no Ctrl key, so these are the whole feature.
          ValueListenableBuilder<int>(
            valueListenable: controller.historyRevision,
            builder: (context, _, __) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _historyKey(Icons.undo_rounded, 'Undo', controller.canUndo, onUndo),
                _historyKey(Icons.redo_rounded, 'Redo', controller.canRedo, onRedo),
                Container(
                  width: 1,
                  height: 24,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  color: c.line,
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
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
                key('', onFind, icon: Icons.search_rounded),
                key('', onFormat, icon: Icons.auto_fix_high_rounded),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyKey(IconData icon, String label, bool enabled, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: IconButton(
        tooltip: label,
        onPressed: enabled ? onTap : null,
        iconSize: 18,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.all(6),
        constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
        icon: Icon(icon),
      ),
    );
  }
}

class _CodeInputFormatter extends TextInputFormatter {
  const _CodeInputFormatter(this.tabSize, this.autoIndent);
  final int tabSize;
  final bool autoIndent;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (!oldValue.selection.isValid || !newValue.selection.isCollapsed ||
        (newValue.composing.isValid && !newValue.composing.isCollapsed)) return newValue;
    final start = oldValue.selection.start;
    final end = oldValue.selection.end;
    if (start < 0 || end > oldValue.text.length || newValue.selection.end != start + 1 ||
        newValue.text.length != oldValue.text.length - (end - start) + 1 ||
        !newValue.text.startsWith(oldValue.text.substring(0, start)) ||
        !newValue.text.endsWith(oldValue.text.substring(end))) return newValue;
    final ch = newValue.text[start];
    const pairs = {'(': ')', '[': ']', '{': '}'};
    if (pairs.containsKey(ch)) {
      final selected = oldValue.text.substring(start, end);
      return TextEditingValue(
        text: oldValue.text.replaceRange(start, end, '$ch$selected${pairs[ch]}'),
        selection: selected.isEmpty ? TextSelection.collapsed(offset: start + 1)
          : TextSelection(baseOffset: start + 1, extentOffset: start + 1 + selected.length),
      );
    }
    if (pairs.containsValue(ch) && start == end && start < oldValue.text.length && oldValue.text[start] == ch) {
      return oldValue.copyWith(selection: TextSelection.collapsed(offset: start + 1), composing: TextRange.empty);
    }
    if (ch == '\n' && autoIndent) {
      final before = oldValue.text.substring(0, start);
      final line = before.substring(before.lastIndexOf('\n') + 1);
      var indent = RegExp(r'^[ \t]*').stringMatch(line) ?? '';
      if (line.trimRight().endsWith(':')) indent += ' ' * tabSize;
      return TextEditingValue(text: newValue.text.replaceRange(start + 1, start + 1, indent),
        selection: TextSelection.collapsed(offset: start + 1 + indent.length));
    }
    return newValue;
  }
}

class _ImportPopup extends StatefulWidget {
  const _ImportPopup({required this.controller, required this.modules, required this.lineHeight,
    required this.charWidth, required this.gutter, required this.topPadding, required this.verticalOffset,
    required this.horizontalOffset, required this.width, required this.height});
  final CodeTextController controller;
  final Iterable<String> modules;
  final double lineHeight, charWidth, gutter, topPadding, verticalOffset, horizontalOffset, width, height;

  @override
  State<_ImportPopup> createState() => _ImportPopupState();
}

class _ImportPopupState extends State<_ImportPopup> {
  TextEditingValue? _lastApplied;
  static final _catalog = _load();
  static final Map<String, Future<List<Map<String, dynamic>>>> _exports = {};
  static final _imports = _catalog.then((data) =>
      (data['imports'] as List? ?? const []).whereType<Map<String, dynamic>>().toList());

  static Future<Map<String, dynamic>> _load() async {
    try {
      final asset = await rootBundle.load('assets/import_catalog.json.gz');
      return jsonDecode(utf8.decode(gzip.decode(asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes)))) as Map<String, dynamic>;
    } catch (_) { return const {}; }
  }

  static Future<List<Map<String, dynamic>>> _knownExports(String source) async {
    var names = const <String>[];
    try { names = await Pyra.moduleExports(source); } catch (_) {}
    if (names.isEmpty) {
      final data = await _catalog;
      final table = data['stdlib_exports'] as Map?;
      names = (table?[source] as List? ?? const []).whereType<String>().toList();
    }
    return [for (final name in names) {'module': name, 'project': source}];
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.controller.value;
    if (value == _lastApplied || !value.selection.isValid || !value.selection.isCollapsed || widget.width < 140) return const SizedBox.shrink();
    final cursor = value.selection.end;
    final before = value.text.substring(0, cursor);
    final line = before.substring(before.lastIndexOf('\n') + 1);
    final from = RegExp(r'^\s*from\s+([A-Za-z_][\w.]*)\s+import\s+([\w]*)$').firstMatch(line);
    final direct = RegExp(r'^\s*(?:import|from)\s+([A-Za-z_\w]*)$').firstMatch(line);
    if (from == null && direct == null) return const SizedBox.shrink();
    final prefix = from?.group(2) ?? direct!.group(1)!;
    final source = from?.group(1);
    final y = widget.topPadding + '\n'.allMatches(before).length * widget.lineHeight - widget.verticalOffset;
    if (y < -widget.lineHeight || y >= widget.height) return const SizedBox.shrink();
    final width = math.min(290.0, widget.width - 12);
    final x = (widget.gutter + (line.length - prefix.length) * widget.charWidth - widget.horizontalOffset)
        .clamp(6.0, widget.width - width - 6).toDouble();
    final below = widget.height - y - widget.lineHeight;
    final down = below >= 95 || y < 100;
    final maxHeight = math.min(210.0, down ? below - 4 : y - 4);
    if (maxHeight < 55) return const SizedBox.shrink();
    final future = source == null ? _imports : (_exports[source] ??= _knownExports(source));
    return Positioned(left: x, width: width, top: down ? y + widget.lineHeight : null,
      bottom: down ? null : widget.height - y,
      child: FutureBuilder<List<Map<String, dynamic>>>(future: future, builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const SizedBox.shrink();
        final items = <String, String>{};
        for (final row in snapshot.data ?? const []) {
          final name = row['module'] as String;
          if (name.startsWith(prefix) && name != prefix) items[name] = row['project'] as String;
          if (items.length == 20) break;
        }
        if (source == null && items.length < 20) {
          for (final name in widget.modules) {
            if (!name.startsWith('_') && name.startsWith(prefix) && name != prefix) items.putIfAbsent(name, () => 'Standard library');
            if (items.length == 20) break;
          }
        }
        if (items.isEmpty) return const SizedBox.shrink();
        final c = AppColors.of(context);
        return Material(color: c.surface, elevation: 6, shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12), side: BorderSide(color: c.line)), clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(constraints: BoxConstraints(maxHeight: maxHeight), child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.fromLTRB(10, 6, 10, 4), child: Row(children: [
              Icon(Icons.code_rounded, size: 14, color: c.inkSoft), const SizedBox(width: 6),
              Expanded(child: Text(source == null ? 'Python imports' : 'Exports in $source',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c.inkSoft))),
            ])),
            Flexible(child: ListView.builder(shrinkWrap: true, padding: EdgeInsets.zero, itemCount: items.length,
              itemBuilder: (context, index) {
                final entry = items.entries.elementAt(index);
                return InkWell(onTap: () {
                  final begin = cursor - prefix.length;
                  final tail = RegExp(r'^[A-Za-z_0-9]*').stringMatch(value.text.substring(cursor))!.length;
                  final next = TextEditingValue(text: value.text.replaceRange(begin, cursor + tail, entry.key),
                    selection: TextSelection.collapsed(offset: begin + entry.key.length));
                  _lastApplied = next;
                  widget.controller.breakGroup();
                  widget.controller.value = next;
                  widget.controller.breakGroup();
                }, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Row(children: [
                  Expanded(child: Text(entry.key, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12, color: c.ink))),
                  const SizedBox(width: 4),
                  Flexible(child: Text(entry.value, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: c.inkSoft))),
                ])));
              })),
          ])),
        );
      }),
    );
  }
}

class CompletionBar extends StatelessWidget {
  const CompletionBar({super.key, required this.controller});
  final CodeTextController controller;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TextEditingValue>(
    valueListenable: controller,
    builder: (context, value, _) {
      // View.of reads the platform insets directly: the Scaffold has already
      // consumed viewInsets by the time this bar builds, which hid it entirely.
      if (View.of(context).viewInsets.bottom <= 0 || !value.selection.isValid ||
          !value.selection.isCollapsed) return const SizedBox.shrink();
      final before = value.text.substring(0, value.selection.end);
      final line = before.substring(before.lastIndexOf('\n') + 1);
      final prefix = RegExp(r'[A-Za-z_][A-Za-z_0-9]*$').stringMatch(line);
      if (prefix == null || prefix.length < 2 || line.trimLeft().startsWith('#')) return const SizedBox.shrink();
      final imports = RegExp(r'^\s*(?:from|import)\s').hasMatch(line);
      if (imports) return const SizedBox.shrink();
      final palette = controller.palette;
      final excluded = tokenizePython(value.text, palette)
          .where((token) => token.color == palette.comment || token.color == palette.string).toList();
      final prefixStart = value.selection.end - prefix.length;
      if (excluded.any((token) => token.start <= prefixStart && prefixStart < token.end)) {
        return const SizedBox.shrink();
      }
      final pool = <String>{..._builtins, ..._keywords};
      {
        for (final match in RegExp(r'\b[A-Za-z_][A-Za-z_0-9]*\b').allMatches(value.text)) {
          if (match.start != prefixStart && !excluded.any((token) => token.start <= match.start && match.start < token.end)) {
            pool.add(match.group(0)!);
          }
        }
      }
      final matches = pool.where((name) => name != prefix && name.startsWith(prefix)).toList()..sort();
      if (matches.isEmpty) return const SizedBox.shrink();
      return SizedBox(height: 38, child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [for (final name in matches.take(8)) Padding(padding: const EdgeInsets.only(right: 5),
          child: ActionChip(label: Text(name, style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11)), onPressed: () {
            final end = value.selection.end;
            final start = end - prefix.length;
            final tail = RegExp(r'^[A-Za-z_0-9]*').stringMatch(value.text.substring(end))!.length;
            controller.breakGroup();
            controller.value = TextEditingValue(text: value.text.replaceRange(start, end + tail, name),
              selection: TextSelection.collapsed(offset: start + name.length));
            controller.breakGroup();
          }))],
      ));
    },
  );
}

/// Keyboard shortcuts that matter in a code editor.
class EditorShortcuts extends StatelessWidget {
  const EditorShortcuts({
    super.key,
    required this.controller,
    required this.tabSize,
    this.autoIndent = true,
    required this.child,
  });

  final CodeTextController controller;
  final int tabSize;
  final Widget child;
  final bool autoIndent;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final shift = keys.isShiftPressed;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyZ) {
      if (keys.isShiftPressed) {
        controller.redo();
      } else {
        controller.undo();
      }
      return KeyEventResult.handled;
    }
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyY) {
      controller.redo();
      return KeyEventResult.handled;
    }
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
        controller.breakGroup();
        controller.value = value.copyWith(
          text: value.text.replaceRange(start, selection.end, indented),
          selection: TextSelection(
            baseOffset: start,
            extentOffset: start + indented.length,
          ),
        );
        controller.breakGroup();
      } else {
        controller.breakGroup();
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
        controller.breakGroup();
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter && autoIndent) {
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
      controller.breakGroup();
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
      controller.breakGroup();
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
