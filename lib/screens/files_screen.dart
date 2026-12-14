import 'package:flutter/material.dart';

import '../app_state.dart';
import '../python.dart';
import '../theme.dart';

class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  List<ScriptFile> _files = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final files = await Pyra.files();
    if (mounted) {
      setState(() {
        _files = files;
        _loading = false;
      });
    }
  }

  Future<void> _create() async {
    final app = AppScope.of(context);
    final controller = TextEditingController(text: 'script.py');
    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        final c = AppColors.of(context);
        return AlertDialog(
          backgroundColor: c.surface,
          title: Text(
            'New script',
            style: TextStyle(fontFamily: 'Inter', color: c.ink, fontSize: 17),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: TextStyle(fontFamily: 'JetBrainsMono', color: c.ink),
            decoration: InputDecoration(
              hintText: 'name.py',
              hintStyle: TextStyle(color: c.inkFaint),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Cancel', style: TextStyle(color: c.inkSoft)),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(controller.text.trim()),
              style: FilledButton.styleFrom(backgroundColor: c.primary),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
    if (name != null && name.isNotEmpty) {
      await app.newFile(name);
      await _refresh();
    }
  }

  Future<void> _confirmDelete(ScriptFile file) async {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(
          'Delete ${file.name}?',
          style: TextStyle(fontFamily: 'Inter', color: c.ink, fontSize: 16),
        ),
        content: Text(
          'This removes the file from the app.',
          style: TextStyle(fontFamily: 'Inter', color: c.inkSoft, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel', style: TextStyle(color: c.inkSoft)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: c.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await app.deleteFile(file.name);
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 12, 6),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.arrow_back_rounded, color: c.ink),
                    ),
                    Expanded(
                      child: Text(
                        'Scripts',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _create,
                      icon: Icon(Icons.add_rounded, color: c.primary),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? Center(
                        child: CircularProgressIndicator(color: c.primary, strokeWidth: 2),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                        children: [
                          for (final file in _files)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(Radii.md),
                                  onTap: () async {
                                    await app.openFile(file.name);
                                    if (context.mounted) Navigator.of(context).pop();
                                  },
                                  onLongPress: () => _confirmDelete(file),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 13),
                                    decoration: BoxDecoration(
                                      color: c.surface.withValues(alpha: 0.72),
                                      borderRadius: BorderRadius.circular(Radii.md),
                                      border: Border.all(
                                        color: file.name == app.fileName
                                            ? c.primary
                                            : c.line,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.description_outlined,
                                          size: 18,
                                          color: file.name == app.fileName
                                              ? c.primary
                                              : c.inkSoft,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            file.name,
                                            style: TextStyle(
                                              fontFamily: 'JetBrainsMono',
                                              fontSize: 13,
                                              color: c.ink,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${(file.size / 1024).toStringAsFixed(1)} kB',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 11,
                                            color: c.inkFaint,
                                          ),
                                        ),
                                      ],
                                    ),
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
}
