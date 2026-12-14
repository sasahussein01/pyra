import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../glass.dart';
import '../python.dart';
import '../theme.dart';

class _CatalogEntry {
  const _CatalogEntry(this.name, this.downloads);
  final String name;
  final int downloads;
}

/// The package manager. The catalog is the real PyPI download ranking, the
/// detail sheet asks pypi.org for the package, and Install downloads and
/// unpacks the wheel on the device.
class PackagesScreen extends StatefulWidget {
  const PackagesScreen({super.key, this.demo});

  /// A package name passed through the launch intent (`--es demo <name>`) so a
  /// build check can drive a real install without tapping. Null in normal use.
  final String? demo;

  @override
  State<PackagesScreen> createState() => _PackagesScreenState();
}

class _PackagesScreenState extends State<PackagesScreen> {
  final TextEditingController _query = TextEditingController();
  List<_CatalogEntry> _catalog = const [];
  List<InstalledPackage> _installed = const [];
  bool _loading = true;
  String _filter = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await rootBundle.load('assets/pypi_top.json.gz');
      final decoded = utf8.decode(gzip.decode(data.buffer.asUint8List()));
      final rows = jsonDecode(decoded) as List<dynamic>;
      _catalog = rows
          .whereType<Map>()
          .map((row) => _CatalogEntry(
                (row['n'] ?? '').toString(),
                (row['d'] as num?)?.toInt() ?? 0,
              ))
          .toList(growable: false);
    } catch (_) {
      _catalog = const [];
    }
    await _refreshInstalled();
    if (mounted) setState(() => _loading = false);
    final demo = widget.demo;
    if (demo != null && demo.isNotEmpty) {
      _query.text = demo;
      setState(() => _filter = demo);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted) await _openPackage(demo, autoInstall: true);
    }
  }

  Future<void> _refreshInstalled() async {
    try {
      final list = await Pyra.installed();
      if (mounted) setState(() => _installed = list);
    } catch (_) {}
  }

  List<_CatalogEntry> get _results {
    if (_filter.isEmpty) return _catalog.take(80).toList();
    final needle = _filter.toLowerCase();
    final starts = <_CatalogEntry>[];
    final contains = <_CatalogEntry>[];
    for (final entry in _catalog) {
      final name = entry.name.toLowerCase();
      if (name.startsWith(needle)) {
        starts.add(entry);
      } else if (name.contains(needle)) {
        contains.add(entry);
      }
      if (starts.length >= 80) break;
    }
    return [...starts, ...contains].take(80).toList();
  }

  bool _isInstalled(String name) =>
      _installed.any((p) => p.name.toLowerCase() == name.toLowerCase());

  Future<void> _openPackage(String name, {bool autoInstall = false}) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _PackageSheet(
        name: name,
        installed: _isInstalled(name),
        autoInstall: autoInstall,
        onInstalled: _refreshInstalled,
      ),
    );
    await _refreshInstalled();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final results = _results;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 14, 6),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.arrow_back_rounded, color: c.ink),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Packages',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: c.ink,
                            ),
                          ),
                          Text(
                            '${_catalog.length} PyPI projects · ${_installed.length} installed',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11.5,
                              color: c.inkFaint,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _refreshInstalled,
                      icon: Icon(Icons.refresh_rounded, color: c.inkSoft),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: GlassPanel(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  radius: Radii.md,
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded, size: 18, color: c.inkFaint),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _query,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            color: c.ink,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: 'Search 15,000 PyPI packages',
                            hintStyle: TextStyle(color: c.inkFaint, fontSize: 13.5),
                          ),
                          onChanged: (value) => setState(() => _filter = value.trim()),
                          onSubmitted: (value) {
                            final name = value.trim();
                            if (name.isNotEmpty) _openPackage(name);
                          },
                        ),
                      ),
                      if (_filter.isNotEmpty)
                        IconButton(
                          onPressed: () {
                            _query.clear();
                            setState(() => _filter = '');
                          },
                          icon: Icon(Icons.close_rounded, size: 18, color: c.inkFaint),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _loading
                    ? Center(
                        child: CircularProgressIndicator(color: c.primary, strokeWidth: 2),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                        children: [
                          if (_filter.isEmpty && _installed.isNotEmpty) ...[
                            _label(context, 'INSTALLED'),
                            for (final pkg in _installed)
                              _PackageRow(
                                name: pkg.name,
                                subtitle: pkg.version,
                                installed: true,
                                badge: pkg.runtime ? 'runtime' : 'bundled',
                                onTap: () => _openPackage(pkg.name),
                              ),
                            const SizedBox(height: 10),
                          ],
                          _label(context,
                              _filter.isEmpty ? 'MOST DOWNLOADED' : 'MATCHES'),
                          for (final entry in results)
                            _PackageRow(
                              name: entry.name,
                              subtitle: _human(entry.downloads),
                              installed: _isInstalled(entry.name),
                              onTap: () => _openPackage(entry.name),
                            ),
                          if (results.isEmpty && _filter.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 26),
                              child: Center(
                                child: Text(
                                  'Not in the local index — tap Enter to look it up on PyPI.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 12.5,
                                    color: c.inkFaint,
                                  ),
                                ),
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

  Widget _label(BuildContext context, String text) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
      child: Text(
        text,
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

  String _human(int downloads) {
    if (downloads >= 1000000000) {
      return '${(downloads / 1000000000).toStringAsFixed(1)}B downloads / month';
    }
    if (downloads >= 1000000) {
      return '${(downloads / 1000000).toStringAsFixed(1)}M downloads / month';
    }
    if (downloads >= 1000) {
      return '${(downloads / 1000).toStringAsFixed(0)}k downloads / month';
    }
    return '$downloads downloads / month';
  }
}

class _PackageRow extends StatelessWidget {
  const _PackageRow({
    required this.name,
    required this.subtitle,
    required this.installed,
    required this.onTap,
    this.badge,
  });

  final String name;
  final String subtitle;
  final bool installed;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.md),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: c.surface.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(color: c.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: c.primarySoft,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(Icons.extension_rounded, size: 17, color: c.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          color: c.inkFaint,
                        ),
                      ),
                    ],
                  ),
                ),
                if (installed)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: c.successSoft,
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                    child: Text(
                      badge ?? 'installed',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: c.success,
                      ),
                    ),
                  )
                else
                  Icon(Icons.chevron_right_rounded, color: c.inkFaint, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PackageSheet extends StatefulWidget {
  const _PackageSheet({
    required this.name,
    required this.installed,
    required this.onInstalled,
    this.autoInstall = false,
  });

  final String name;
  final bool installed;
  final bool autoInstall;
  final Future<void> Function() onInstalled;

  @override
  State<_PackageSheet> createState() => _PackageSheetState();
}

class _PackageSheetState extends State<_PackageSheet> {
  PypiPackage? _info;
  String? _error;
  bool _busy = false;
  final List<String> _log = [];
  bool _installedNow = false;
  StreamSubscription<RunEvent>? _sub;
  final ScrollController _logScroll = ScrollController();
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _fetch().then((_) {
      if (widget.autoInstall && mounted) _install();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _logScroll.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    try {
      final info = await Pyra.pypiInfo(widget.name);
      if (!mounted) return;
      setState(() {
        _info = info;
        _error = info == null ? 'No such project on PyPI.' : null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _install() async {
    final runId = 'pip-${DateTime.now().microsecondsSinceEpoch}';
    setState(() {
      _busy = true;
      _done = false;
      _log.clear();
    });
    _sub = Pyra.events.listen((event) {
      if (event.runId != runId) return;
      if (event.type == 'output' && event.stream == 'pip') {
        setState(() {
          _log.addAll(event.text.split('\n').where((l) => l.trim().isNotEmpty));
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_logScroll.hasClients) {
            _logScroll.jumpTo(_logScroll.position.maxScrollExtent);
          }
        });
      }
    });
    try {
      final raw = await Pyra.install(widget.name, runId);
      final json = jsonDecode(raw) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _busy = false;
        _done = json['ok'] == true;
        _installedNow = _done;
        if (json['ok'] != true) {
          _log.add(json['native'] == true
              ? 'This package needs compiled code. Pyra already bundles numpy, pandas, matplotlib, pillow and requests.'
              : 'Failed: ${json['error'] ?? 'unknown error'}');
        }
      });
      await widget.onInstalled();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _log.add('Failed: $e');
        });
      }
    } finally {
      await _sub?.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final info = _info;
    return DraggableScrollableSheet(
      initialChildSize: 0.62,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => Container(
        margin: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.xl),
          border: Border.all(color: c.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      info?.name ?? widget.name,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: c.inkSoft),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                _error ??
                    (info == null
                        ? 'asking pypi.org…'
                        : '${info.version}${info.pure ? " · pure Python" : " · ships compiled code"}'),
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12.5,
                  color: _error != null ? c.danger : c.inkSoft,
                ),
              ),
            ),
            if (info != null && info.summary.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Text(
                  info.summary,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    height: 1.45,
                    color: c.ink,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: FilledButton.icon(
                        onPressed: _busy || widget.installed || _installedNow || info == null
                            ? null
                            : _install,
                        style: FilledButton.styleFrom(
                          backgroundColor: c.primary,
                          foregroundColor: c.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(Radii.md),
                          ),
                        ),
                        icon: _busy
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                widget.installed || _installedNow
                                    ? Icons.check_rounded
                                    : Icons.download_rounded,
                                size: 18,
                              ),
                        label: Text(
                          _busy
                              ? 'Installing…'
                              : widget.installed || _installedNow
                                  ? 'Installed'
                                  : 'Install',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Container(
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF05070C),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: _log.isEmpty
                    ? Center(
                        child: Text(
                          'Install log appears here — the real download.',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        controller: _logScroll,
                        child: Text(
                          _log.join('\n'),
                          style: const TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 11.5,
                            height: 1.5,
                            color: Color(0xFFC8D3E8),
                          ),
                        ),
                      ),
              ),
            ),
            if (_done)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_rounded, size: 16, color: c.success),
                    const SizedBox(width: 6),
                    Text(
                      'Installed — import it in your script.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        color: c.success,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
