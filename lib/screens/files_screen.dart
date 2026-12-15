import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../python.dart';
import '../theme.dart';


class _Template {
  const _Template(this.name, this.file, this.summary, this.code);
  final String name;
  final String file;
  final String summary;
  final String code;
}

const _templates = [
  _Template('Hello world', 'hello.py', 'Print one line', 'print("Hello from Pyra")\n'),
  _Template('Input and print', 'greet.py', 'Reads what you type',
      'name = input("Your name: ")\nprint(f"Hello, {name}!")\n'),
  _Template('Tkinter window', 'window.py', 'A real Tk window',
      'import tkinter as tk\n\nroot = tk.Tk()\nroot.title("Pyra Tk")\n'
      'tk.Label(root, text="Hello from Tk", font=("Helvetica", 18)).pack(padx=40, pady=30)\n'
      'tk.Button(root, text="Close", command=root.destroy).pack(pady=10)\nroot.mainloop()\n'),
  _Template('Class example', 'shapes.py', 'A class with a method',
      'class Shape:\n    def __init__(self, name):\n        self.name = name\n\n'
      '    def describe(self):\n        return f"I am a {self.name}"\n\n\n'
      'print(Shape("circle").describe())\n'),
];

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

  Future<void> _fromTemplate() async {
    final app = AppScope.of(context);
    final template = await showModalBottomSheet<_Template>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheet) {
        final c = AppColors.of(sheet);
        return Container(
          decoration: BoxDecoration(color: c.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(18))),
          child: SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 6), child: Row(children: [
              Icon(Icons.dashboard_customize_rounded, size: 18, color: c.inkSoft),
              const SizedBox(width: 8),
              Text('Start from a template', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.ink)),
            ])),
            for (final entry in _templates)
              ListTile(
                title: Text(entry.name, style: TextStyle(fontSize: 14, color: c.ink)),
                subtitle: Text(entry.summary, style: TextStyle(fontSize: 11.5, color: c.inkSoft)),
                trailing: Text(entry.file, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, color: c.inkFaint)),
                onTap: () => Navigator.of(sheet).pop(entry),
              ),
            const SizedBox(height: 8),
          ])),
        );
      },
    );
    if (!mounted || template == null) return;
    final name = await _askName('New script from template', initial: template.file);
    if (!mounted || name == null) return;
    final path = _path(name.toLowerCase().endsWith('.py') ? name : '$name.py');
    try {
      await Pyra.createFile(path, template.code);
      await app.openFile(path);
      if (mounted) Navigator.of(context).pop();
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Could not create the file')));
      }
    }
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
      appBar: PyraAppBar(
        label: 'Files',
        actions: [
          IconButton(tooltip: 'Open from device', onPressed: _import, icon: const Icon(Icons.file_open_rounded)),
          IconButton(tooltip: 'New folder', onPressed: () => _create(true), icon: const Icon(Icons.create_new_folder_rounded)),
          IconButton(tooltip: 'New from template', onPressed: _fromTemplate, icon: const Icon(Icons.dashboard_customize_rounded)),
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
