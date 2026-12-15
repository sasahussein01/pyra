import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../python.dart';
import '../theme.dart';

class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  String _folder = '';
  List<ScriptFile> _entries = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final folder = _folder;
    try {
      final entries = await Pyra.browseFiles(folder);
      if (mounted && _folder == folder) {
        setState(() {
          _entries = entries;
          _error = null;
          _loading = false;
        });
      }
    } on PlatformException catch (e) {
      if (mounted && _folder == folder) {
        setState(() {
          _error = e.message ?? 'Could not open folder';
          _loading = false;
        });
      }
    }
  }

  void _browse(String folder) {
    setState(() {
      _folder = folder;
      _loading = true;
    });
    _refresh();
  }

  String _path(String leaf) => _folder.isEmpty ? leaf : '$_folder/$leaf';

  Future<String?> _askName(String title, {String initial = ''}) =>
      showDialog<String>(context: context, builder: (_) => _NameDialog(title: title, initial: initial));

  Future<void> _action(Future<void> Function() act) async {
    try {
      await act();
      if (mounted) await _refresh();
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Action failed')));
      }
    }
  }

  Future<void> _create(bool folder) async {
    final app = AppScope.of(context);
    final leaf = await _askName(folder ? 'New folder' : 'New script', initial: folder ? '' : 'script.py');
    if (!mounted || leaf == null) return;
    await _action(() => folder ? Pyra.createFolder(_path(leaf)) : app.newFile(_path(leaf)));
  }

  Future<void> _import() async {
    await _action(() async {
      final doc = await Pyra.importScript();
      if (!mounted || doc == null) return;
      final name = await _askName('Import into workspace', initial: doc['name'] as String);
      if (!mounted || name == null) return;
      final path = _path(name.toLowerCase().endsWith('.py') ? name : '$name.py');
      await Pyra.createFile(path, doc['content'] as String);
    });
  }

  Future<void> _change(ScriptFile entry, String action) async {
    final app = AppScope.of(context);
    if (action == 'Save as') {
      await _action(() async {
        await app.saveNow();
        final saved = await Pyra.exportScript(entry.leaf, await Pyra.readFile(entry.name));
        if (saved == true && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to device')));
        }
      });
      return;
    }
    if (action == 'Delete') {
      final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: Text('Delete ${entry.leaf}?'),
        content: Text(entry.directory ? 'Only an empty folder can be deleted.' : 'This removes the file from Pyra.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ));
      if (mounted && confirmed == true) await _action(() => app.deleteFile(entry.name));
      return;
    }
    final leaf = await _askName(action, initial: action == 'Rename' ? entry.leaf : 'copy_${entry.leaf}');
    if (!mounted || leaf == null || _path(leaf) == entry.name) return;
    await _action(() async {
      if (action == 'Rename') {
        await app.renameWorkspaceEntry(entry.name, _path(leaf));
      } else {
        await app.saveNow();
        await Pyra.duplicateFile(entry.name, _path(leaf));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: const TextStyle(color: Colors.white, fontFamily: 'Inter', fontWeight: FontWeight.w700, fontSize: 17),
        title: const Text('Files'),
        actions: [
          IconButton(tooltip: 'Open from device', onPressed: _import, icon: const Icon(Icons.file_open_rounded)),
          IconButton(tooltip: 'New folder', onPressed: () => _create(true), icon: const Icon(Icons.create_new_folder_rounded)),
          IconButton(tooltip: 'New script', onPressed: () => _create(false), icon: const Icon(Icons.note_add_rounded)),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          ListTile(
            leading: IconButton(
              tooltip: 'Parent folder',
              onPressed: _folder.isEmpty ? null : () => _browse(_folder.split('/').take(_folder.split('/').length - 1).join('/')),
              icon: const Icon(Icons.arrow_upward_rounded),
            ),
            title: Text(_folder.isEmpty ? 'Workspace' : 'Workspace / $_folder', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          Divider(height: 1, color: c.line),
          Expanded(child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
              ? Center(child: Text(_error!))
              : _entries.isEmpty
                ? const Center(child: Text('This folder is empty.'))
                : ListView.builder(
                  itemCount: _entries.length,
                  itemBuilder: (context, i) {
                    final entry = _entries[i];
                    return ListTile(
                      leading: Icon(entry.directory ? Icons.folder_outlined : Icons.description_outlined),
                      title: Text(entry.leaf, maxLines: 1, overflow: TextOverflow.ellipsis),
                      selected: entry.name == app.fileName,
                      onTap: entry.directory ? () => _browse(entry.name) : () => _action(() async {
                        await app.openFile(entry.name);
                        if (mounted) Navigator.of(this.context).pop();
                      }),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Actions for ${entry.leaf}',
                        onSelected: (value) => _change(entry, value),
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'Rename', child: Text('Rename')),
                          if (!entry.directory) const PopupMenuItem(value: 'Duplicate', child: Text('Duplicate')),
                          if (!entry.directory) const PopupMenuItem(value: 'Save as', child: Text('Save as')),
                          const PopupMenuItem(value: 'Delete', child: Text('Delete')),
                        ],
                      ),
                    );
                  },
                )),
        ]),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});
  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);
  String? _error;

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty || name == '.' || name == '..' || name.contains(RegExp(r'[/\\]'))) {
      setState(() => _error = 'Enter a name without slashes.');
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(controller: _controller, autofocus: true,
      decoration: InputDecoration(labelText: 'Name', errorText: _error),
      onSubmitted: (_) => _submit()),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _submit, child: const Text('Save')),
    ],
  );
}
