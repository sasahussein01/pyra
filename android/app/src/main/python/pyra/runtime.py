"""Pyra's Python side.

Everything the app promises, it does here: it compiles and runs real Python in
this process, it lints with pyflakes, it formats with autopep8, and it installs
pure-Python wheels from PyPI by downloading and unpacking them for real.

Nothing in this file fakes output. When something cannot work on Android, the
caller gets the real exception text.
"""

import builtins
import io
import json
import os
import sys
import threading
import time
import traceback

_FILES = None
_CACHE = None
_PYLIB = None
_NATIVE_LIBS = None
_REPL_GLOBALS = None
_THREADS = {}
_STOP = {}
_LOCK = threading.Lock()
_PIP_MAX_BYTES = 40 * 1024 * 1024


# --------------------------------------------------------------------------
# bridge


def _bridge():
    from java import jclass

    return jclass("com.sasahussein.pyra.PyraBridge")


class _Sink(io.TextIOBase):
    """A stream that forwards every write to the app's console."""

    def __init__(self, run_id, stream):
        self.run_id = run_id
        self.stream = stream

    def write(self, text):
        if text:
            try:
                _bridge().emit(self.run_id, self.stream, text)
            except Exception:
                pass
        return len(text)

    def flush(self):
        return None

    def isatty(self):
        return False

    def writable(self):
        return True


# --------------------------------------------------------------------------
# setup


def configure(files_dir, cache_dir, py_version="", native_libs=None):
    global _FILES, _CACHE, _PYLIB, _NATIVE_LIBS
    _NATIVE_LIBS = native_libs
    _FILES = files_dir
    _CACHE = cache_dir
    _PYLIB = os.path.join(files_dir, "pylib")
    os.makedirs(_PYLIB, exist_ok=True)
    os.makedirs(os.path.join(_CACHE, "mpl"), exist_ok=True)
    os.environ.setdefault("MPLCONFIGDIR", os.path.join(_CACHE, "mpl"))
    os.environ.setdefault("HOME", files_dir)
    os.environ.setdefault("TMPDIR", cache_dir)
    _load_runtime_packages()
    try:
        import matplotlib

        matplotlib.use("Agg")
    except Exception:
        pass


def _load_runtime_packages():
    """Put everything installed from the Packages screen on sys.path."""
    if not _PYLIB:
        return
    for entry in sorted(os.listdir(_PYLIB)):
        path = os.path.join(_PYLIB, entry)
        if os.path.isdir(path) and path not in sys.path:
            sys.path.insert(0, path)


def describe():
    info = {
        "version": sys.version.split()[0],
        "implementation": sys.implementation.name,
        "platform": sys.platform,
        "executable": sys.executable,
        "stdlib": os.path.dirname(os.__file__),
        "stdlibModules": sorted(sys.stdlib_module_names),
        "packages": [p["name"] for p in _installed()],
    }
    return json.dumps(info)


def module_exports(name):
    """Read known exports from the installed module's source without importing it."""
    import ast
    import importlib.machinery
    import zipimport

    parts = name.split(".")
    if not parts or not all(part.isidentifier() for part in parts):
        return "[]"
    path = None
    spec = None
    try:
        for i in range(len(parts)):
            spec = importlib.machinery.PathFinder.find_spec(".".join(parts[:i + 1]), path)
            if spec is None:
                return "[]"
            path = spec.submodule_search_locations
            if i + 1 < len(parts) and path is None:
                return "[]"
        if not isinstance(spec.loader, (importlib.machinery.SourceFileLoader, zipimport.zipimporter)):
            return "[]"
        source = spec.loader.get_source(name)
        if not source or len(source) > 1_000_000:
            return "[]"
        tree = ast.parse(source)
    except (ImportError, OSError, SyntaxError, ValueError):
        return "[]"
    entries = set()
    explicit = None
    for node in tree.body:
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
            entries.add(node.name)
        elif isinstance(node, (ast.Import, ast.ImportFrom)):
            entries.update(a.asname or a.name.split(".")[0] for a in node.names if a.name != "*")
        elif isinstance(node, (ast.Assign, ast.AnnAssign)):
            targets = node.targets if isinstance(node, ast.Assign) else [node.target]
            for target in targets:
                if isinstance(target, ast.Name):
                    entries.add(target.id)
                    if target.id == "__all__":
                        try:
                            raw = ast.literal_eval(node.value)
                            if isinstance(raw, (list, tuple)) and all(isinstance(v, str) for v in raw):
                                explicit = raw
                        except (ValueError, TypeError, SyntaxError):
                            pass
    values = explicit if explicit is not None else entries
    return json.dumps(sorted(v for v in values if v.isidentifier() and not v.startswith("_")))


# --------------------------------------------------------------------------
# running code


def _async_raise(thread_ident, exc_type):
    """Raise inside a running thread so Stop interrupts a busy loop."""
    import ctypes

    if thread_ident is None:
        return False
    res = ctypes.pythonapi.PyThreadState_SetAsyncExc(
        ctypes.c_ulong(thread_ident), ctypes.py_object(exc_type)
    )
    if res > 1:
        ctypes.pythonapi.PyThreadState_SetAsyncExc(ctypes.c_ulong(thread_ident), None)
        return False
    return res == 1


def request_stop(run_id):
    _STOP[run_id] = True
    ident = _THREADS.get(run_id)
    return _async_raise(ident, KeyboardInterrupt)


def _make_input(run_id, out):
    def _input(prompt=""):
        if prompt:
            out.write(str(prompt))
        return _bridge().requestInput(run_id, str(prompt))

    return _input


def run(run_id, code, filename="main.py"):
    """Run code in a worker thread and stream its output to the app."""
    worker = threading.Thread(
        target=_execute, args=(run_id, code, filename), daemon=True
    )
    worker.start()
    _THREADS[run_id] = worker.ident
    return json.dumps({"started": True})


def _execute(run_id, code, filename):
    out = _Sink(run_id, "stdout")
    err = _Sink(run_id, "stderr")
    start = time.time()
    status = 0
    old_out, old_err, old_in = sys.stdout, sys.stderr, builtins.input
    sys.stdout, sys.stderr = out, err
    builtins.input = _make_input(run_id, out)
    scope = {
        "__name__": "__main__",
        "__file__": filename,
        "__builtins__": builtins,
        "__doc__": None,
    }
    try:
        exec(compile(code, filename, "exec"), scope)
    except SystemExit as exc:
        status = 0 if exc.code is None else (exc.code if isinstance(exc.code, int) else 1)
    except KeyboardInterrupt:
        err.write("\nKeyboardInterrupt: stopped\n")
        status = 130
    except BaseException:
        traceback.print_exc(file=err)
        status = 1
    finally:
        sys.stdout, sys.stderr = old_out, old_err
        builtins.input = old_in
        _STOP.pop(run_id, None)
        _THREADS.pop(run_id, None)
    elapsed = round(time.time() - start, 3)
    try:
        _bridge().event(
            run_id, "exit", json.dumps({"status": status, "elapsed": elapsed})
        )
    except Exception:
        pass


def repl(code):
    """One-shot evaluation that keeps its namespace between calls."""
    global _REPL_GLOBALS
    if _REPL_GLOBALS is None:
        repl_reset()
    out = io.StringIO()
    old = sys.stdout
    sys.stdout = out
    try:
        try:
            compiled = compile(code, "<console>", "eval")
        except SyntaxError:
            compiled = compile(code, "<console>", "exec")
            exec(compiled, _REPL_GLOBALS)
        else:
            value = eval(compiled, _REPL_GLOBALS)
            if value is not None:
                print(repr(value))
    except SystemExit:
        pass
    except BaseException:
        sys.stdout = old
        return "".join(traceback.format_exception_only(*sys.exc_info()[:2])).rstrip()
    finally:
        sys.stdout = old
    return out.getvalue().rstrip("\n")


def repl_reset():
    global _REPL_GLOBALS
    _REPL_GLOBALS = {"__name__": "__main__", "__builtins__": builtins}
    return json.dumps({"reset": True})


# --------------------------------------------------------------------------
# linting and formatting


_FLAKE_CODES = {
    "UnusedImport": "F401",
    "UnusedVariable": "F841",
    "UndefinedName": "F821",
    "UndefinedLocal": "F821",
    "UndefinedExport": "F822",
    "RedefinedWhileUnused": "F811",
    "ImportShadowedByLoopVar": "F402",
    "ImportStarUsed": "F403",
    "ImportStarUsage": "F405",
    "ImportStarNotPermitted": "F406",
    "FutureFeatureNotDefined": "F407",
    "LateFutureImport": "F404",
    "DuplicateArgument": "F831",
    "MultiValueRepeatedKeyLiteral": "F601",
    "MultiValueRepeatedKeyVariable": "F602",
    "TwoStarredExpressions": "F622",
    "TooManyExpressionsInStarredAssignment": "F621",
    "IfTuple": "F634",
    "AssertTuple": "F631",
    "RaiseNotImplemented": "F901",
    "ForwardAnnotationSyntaxError": "F722",
    "StringDotFormatExtraPositionalArguments": "F523",
    "PercentFormatInvalidFormat": "F501",
    "BreakOutsideLoop": "F701",
    "ContinueOutsideLoop": "F702",
    "DefaultExceptNotLast": "F707",
    "ReturnOutsideFunction": "F706",
    "ReturnWithArgsInsideGenerator": "F708",
}


def _unclosed_bracket_fix(source, filename, exc):
    import io
    import tokenize

    if exc.msg not in {"'(' was never closed", "'[' was never closed", "'{' was never closed"}:
        return None
    lines = source.split("\n")
    line = exc.lineno or 0
    if not 1 <= line <= len(lines) or any(part.strip() for part in lines[line:]):
        return None
    opening = {"(": ")", "[": "]", "{": "}"}
    stack = []
    tokens = tokenize.generate_tokens(io.StringIO(source).readline)
    try:
        for token in tokens:
            if token.type == tokenize.COMMENT and token.start[0] == line:
                return None
            if token.type != tokenize.OP:
                continue
            if token.string in opening:
                stack.append(token)
            elif token.string in opening.values():
                if not stack or opening[stack[-1].string] != token.string:
                    return None
                stack.pop()
    except tokenize.TokenError:
        pass
    if len(stack) != 1 or stack[0].start != (line, (exc.offset or 1) - 1):
        return None
    before = lines[line - 1]
    body = before.rstrip()
    after = body + opening[stack[0].string] + before[len(body):]
    lines[line - 1] = after
    try:
        compile("\n".join(lines), filename, "exec", dont_inherit=True)
    except (SyntaxError, ValueError):
        return None
    return {"before": before, "after": after}


def _unused_import_fix(line):
    # Only standalone imports of a small set of standard-library modules.
    # Do not touch project imports, aliases, comments, or multiple names.
    import re
    if re.fullmatch(r"import (?:os|math|re|json|sys)[ \t]*\r?", line):
        return {"before": line, "after": None}
    return None


def lint(code, filename="main.py"):
    """pyflakes + the parser's own syntax error, with line and column."""
    import ast

    found = []
    try:
        ast.parse(code, filename)
    except SyntaxError as exc:
        found.append(
            {
                "line": exc.lineno or 1,
                "col": max((exc.offset or 1) - 1, 0),
                "endCol": max((exc.end_offset or (exc.offset or 1)) - 1, 0),
                "message": exc.msg,
                "code": "E999",
                "severity": "error",
                "fix": _unclosed_bracket_fix(code, filename, exc),
            }
        )
        return json.dumps(found)
    try:
        from pyflakes import api as flakes_api
        from pyflakes import reporter as flakes_reporter

        source_lines = code.splitlines()
        source_text_lines = code.split("\n")

        class Collector(flakes_reporter.Reporter):
            def __init__(self):
                pass

            def unexpectedError(self, name, msg):
                found.append(
                    {
                        "line": 1,
                        "col": 0,
                        "endCol": 1,
                        "message": str(msg),
                        "code": "E902",
                        "severity": "error",
                    }
                )

            def syntaxError(self, name, msg, lineno, offset, text):
                found.append(
                    {
                        "line": lineno or 1,
                        "col": max((offset or 1) - 1, 0),
                        "endCol": max(offset or 1, 1),
                        "message": str(msg),
                        "code": "E999",
                        "severity": "error",
                    }
                )

            def flake(self, message):
                try:
                    text = message.message % message.message_args
                except Exception:
                    text = str(message.message)
                # pyflakes message objects do not carry their F-code; it comes
                # from the message class.
                code = _FLAKE_CODES.get(type(message).__name__, "F000")
                span = 1
                if message.message_args:
                    first = str(message.message_args[0])
                    span = max(len(first.split(".")[0]), 1)
                # Pyflakes uses the AST's zero-based UTF-8 byte offset.
                # Flutter's text offsets instead count UTF-16 code units.
                source = source_lines[message.lineno - 1]
                prefix = source.encode("utf-8")[:message.col].decode("utf-8", "ignore")
                col = len(prefix.encode("utf-16-le")) // 2
                end_col = len(source[:len(prefix) + span].encode("utf-16-le")) // 2
                found.append(
                    {
                        "line": message.lineno,
                        "col": col,
                        "endCol": max(col + 1, end_col),
                        "message": text,
                        "code": code,
                        "fix": _unused_import_fix(source_text_lines[message.lineno - 1]) if code == "F401" else None,
                        "severity": "warning"
                        if code in ("F401", "F841")
                        else "error",
                    }
                )

        flakes_api.check(code, filename, Collector())
    except Exception as exc:  # a broken linter must never break the editor
        found.append(
            {
                "line": 1,
                "col": 0,
                "endCol": 1,
                "message": "linter unavailable: %s" % exc,
                "code": "E000",
                "severity": "info",
            }
        )
    return json.dumps(found)


def format_code(code, max_line=88):
    """isort, then black, then autopep8, then the input untouched.

    Each step is a real formatter running in this interpreter; a failure at any
    step falls through to the next one, so a syntax error never loses the code.
    """
    text = code
    try:
        import isort

        text = isort.code(text)
    except Exception:
        pass
    try:
        import black

        text = black.format_str(
            text, mode=black.Mode(line_length=int(max_line))
        )
    except Exception:
        try:
            import autopep8

            text = autopep8.fix_code(
                text,
                options={
                    "max_line_length": int(max_line),
                    "aggressive": 1,
                    "experimental": True,
                },
            )
        except Exception:
            return code
    if text and not text.endswith("\n"):
        text += "\n"
    return text


# --------------------------------------------------------------------------
# packages


def _installed():
    seen = {}
    try:
        import importlib.metadata as metadata

        for dist in metadata.distributions():
            try:
                name = dist.metadata["Name"]
                if name:
                    seen[name.lower()] = {
                        "name": name,
                        "version": dist.version or "",
                        "runtime": False,
                    }
            except Exception:
                continue
    except Exception:
        pass
    if _PYLIB:
        for entry in sorted(os.listdir(_PYLIB)):
            meta = os.path.join(_PYLIB, entry, "PYRA-PACKAGE.json")
            if os.path.isfile(meta):
                try:
                    data = json.load(open(meta))
                    seen[data["name"].lower()] = {
                        "name": data["name"],
                        "version": data.get("version", ""),
                        "runtime": True,
                    }
                except Exception:
                    pass
    return list(seen.values())


def installed():
    return json.dumps(sorted(_installed(), key=lambda p: p["name"].lower()))


def _http_json(url, timeout=20):
    import urllib.request

    req = urllib.request.Request(url, headers={"User-Agent": "Pyra/1.0"})
    ctx = None
    try:
        import ssl

        try:
            import certifi

            ctx = ssl.create_default_context(cafile=certifi.where())
        except Exception:
            ctx = ssl.create_default_context()
    except Exception:
        ctx = None
    with urllib.request.urlopen(req, timeout=timeout, context=ctx) as response:
        return json.loads(response.read().decode("utf-8"))


def _release(name):
    data = _http_json("https://pypi.org/pypi/%s/json" % name)
    info = data["info"]
    files = data.get("urls") or []
    pure = None
    for f in files:
        fname = f.get("filename", "")
        if fname.endswith(".whl") and ("-none-any.whl" in fname or "-py3-none-any" in fname):
            pure = f
            break
    return {
        "name": info.get("name") or name,
        "version": info.get("version") or "",
        "summary": (info.get("summary") or "").strip(),
        "requires_python": info.get("requires_python") or "",
        "pure": pure is not None,
        "url": (pure or {}).get("url", ""),
        "filename": (pure or {}).get("filename", ""),
        "size": (pure or {}).get("size", 0),
        "has_files": bool(files),
    }


def pypi_info(name):
    try:
        return json.dumps(_release(name))
    except Exception as exc:
        return json.dumps({"error": str(exc), "name": name})


def _download(url, size_hint=0, log=None):
    import urllib.request

    os.makedirs(os.path.join(_CACHE, "wheels"), exist_ok=True)
    target = os.path.join(_CACHE, "wheels", url.rsplit("/", 1)[-1])
    if os.path.isfile(target) and os.path.getsize(target) > 0:
        if log:
            log.write("Using cached %s\n" % os.path.basename(target))
        return target
    req = urllib.request.Request(url, headers={"User-Agent": "Pyra/1.0"})
    with urllib.request.urlopen(req, timeout=60) as response, open(target, "wb") as fh:
        total = 0
        while True:
            chunk = response.read(65536)
            if not chunk:
                break
            total += len(chunk)
            if total > _PIP_MAX_BYTES:
                raise RuntimeError("wheel is larger than Pyra's 40 MB limit")
            fh.write(chunk)
    return target


def _unpack_wheel(wheel_path, name, version, log):
    import zipfile

    safe = name.replace("-", "_").lower()
    target = os.path.join(_PYLIB, "%s-%s" % (safe, version))
    if os.path.isdir(target):
        import shutil

        shutil.rmtree(target)
    os.makedirs(target, exist_ok=True)
    with zipfile.ZipFile(wheel_path) as zf:
        zf.extractall(target)
    meta_path = os.path.join(target, "PYRA-PACKAGE.json")
    with open(meta_path, "w") as fh:
        json.dump({"name": name, "version": version, "source": "pypi"}, fh)
    if target not in sys.path:
        sys.path.insert(0, target)
    return target


def _requirements(wheel_path):
    """Read Requires-Dist from a wheel's METADATA without installing it."""
    import email
    import zipfile

    deps = []
    try:
        with zipfile.ZipFile(wheel_path) as zf:
            meta = [n for n in zf.namelist() if n.endswith(".dist-info/METADATA")]
            if not meta:
                return deps
            raw = zf.read(meta[0]).decode("utf-8", "replace")
        msg = email.message_from_string(raw)
        for value in msg.get_all("Requires-Dist") or []:
            if "extra ==" in value:
                continue
            if 'sys_platform == "win32"' in value or "platform_system == \"Windows\"" in value:
                continue
            name = value.split(";")[0].strip()
            for sep in ("[", " ", "(", "<", ">", "=", "!"):
                name = name.split(sep)[0]
            if name:
                deps.append(name)
    except Exception:
        pass
    return deps


def install(name, run_id=""):
    log = _Sink(run_id, "pip")
    name = (name or "").strip()
    if not name:
        return json.dumps({"ok": False, "error": "no package name"})
    if "==" in name:
        name = name.split("==")[0].strip()
    have = {p["name"].lower(): p for p in _installed()}
    if name.lower() in have:
        log.write("Requirement already satisfied: %s (%s)\n" % (name, have[name.lower()]["version"]))
        return json.dumps({"ok": True, "already": True, "name": name})
    queue = [name]
    done = []
    while queue:
        current = queue.pop(0)
        if current.lower() in have:
            continue
        try:
            log.write("Collecting %s\n" % current)
            rel = _release(current)
        except Exception as exc:
            log.write("ERROR: Could not find a version that satisfies the requirement %s (%s)\n" % (current, exc))
            return json.dumps({"ok": False, "error": str(exc), "name": current})
        if not rel["pure"]:
            log.write(
                "ERROR: %s ships compiled code (no pure-Python wheel on PyPI).\n"
                "       Pyra's bundled set already covers numpy, pandas, matplotlib,\n"
                "       pillow and requests.\n" % current
            )
            return json.dumps({"ok": False, "native": True, "name": current})
        log.write("  Downloading %s (%s)\n" % (rel["filename"], _human(rel["size"])))
        try:
            wheel = _download(rel["url"], rel["size"], log)
        except Exception as exc:
            log.write("ERROR: %s\n" % exc)
            return json.dumps({"ok": False, "error": str(exc), "name": current})
        deps = _requirements(wheel)
        log.write("Installing collected packages: %s\n" % rel["name"])
        try:
            _unpack_wheel(wheel, rel["name"], rel["version"], log)
        except Exception as exc:
            log.write("ERROR: %s\n" % exc)
            return json.dumps({"ok": False, "error": str(exc), "name": current})
        have[rel["name"].lower()] = {"name": rel["name"], "version": rel["version"], "runtime": True}
        done.append("%s-%s" % (rel["name"], rel["version"]))
        log.write("Successfully installed %s-%s\n" % (rel["name"], rel["version"]))
        for dep in deps:
            if dep.lower() not in have:
                queue.append(dep)
    return json.dumps({"ok": True, "installed": done})


def uninstall(name):
    import shutil

    if not _PYLIB:
        return json.dumps({"ok": False})
    safe = (name or "").replace("-", "_").lower()
    removed = []
    for entry in list(os.listdir(_PYLIB)):
        if entry.startswith(safe + "-"):
            path = os.path.join(_PYLIB, entry)
            if os.path.isdir(path):
                shutil.rmtree(path, ignore_errors=True)
                if path in sys.path:
                    sys.path.remove(path)
                removed.append(entry)
    return json.dumps({"ok": bool(removed), "removed": removed})


def _human(size):
    try:
        size = float(size)
    except Exception:
        return "?"
    for unit in ("B", "kB", "MB", "GB"):
        if size < 1024 or unit == "GB":
            return "%.1f %s" % (size, unit)
        size /= 1024.0
    return "?"


# --------------------------------------------------------------------------
# self test: the evidence CI reads back off the device


def _load_native_tkinter():
    """Load the platform extension with its canonical CPython module name."""
    import importlib.machinery
    import importlib.util

    existing = sys.modules.get("_tkinter")
    if existing is not None:
        return existing
    pathname = os.path.join(_NATIVE_LIBS, "libpyra_tkinter.so")
    loader = importlib.machinery.ExtensionFileLoader("_tkinter", pathname)
    spec = importlib.util.spec_from_file_location("_tkinter", pathname, loader=loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    sys.modules["_tkinter"] = module
    return module


def needs_native_window(code, filename):
    import ast
    try:
        tree = ast.parse(code, filename)
    except SyntaxError:
        return False
    for node in ast.walk(tree):
        if isinstance(node, ast.Import) and any(item.name.split(".")[0] == "tkinter" for item in node.names):
            return True
        if isinstance(node, ast.ImportFrom) and (node.module or "").split(".")[0] == "tkinter":
            return True
    return False


def native_extension_available():
    _load_native_tkinter()
    return True


def _load_stdlib_tk(files):
    import importlib.util
    path = os.path.join(files, "native-tkinter")
    spec = importlib.util.spec_from_file_location("tkinter", os.path.join(path, "__init__.py"),
                                                 submodule_search_locations=[path])
    tk = importlib.util.module_from_spec(spec)
    sys.modules["tkinter"] = tk
    spec.loader.exec_module(tk)
    return tk


def _native_tk_env(files):
    os.environ.update(TCL_LIBRARY=os.path.join(files, "tcl8.6"),
                      TK_LIBRARY=os.path.join(files, "tk8.6"),
                      HOME=files, DISPLAY=":0.0")


def _install_density_defaults(tk):
    """Two stock sizes do not follow a phone's density on their own.

    Tk's scaling is set from the display it starts on. This renderer reports a
    fixed 422 ppi whatever the phone is set to, so every point size and every
    widget that measures a font stays at 420 dpi sizes on a 560 dpi screen.
    Tk computes scaling from the display's dpi, so do the same from Android's
    density, once, before the script runs.

    The Treeview row height is the one ttk default that is a fixed pixel number
    rather than a font measurement: a row stays 20 px while a line at this
    density needs more, so every row clips. Raise it to a line's height.

    A script that sets scaling or rowheight itself runs later and keeps its own
    value.
    """
    from java import jclass
    try:
        from tkinter import font as tkfont
        from tkinter import ttk
    except Exception:
        return

    def android_dpi():
        metrics = jclass("android.content.res.Resources").getSystem().getDisplayMetrics()
        for name in ("densityDpi", "xdpi", "ydpi"):
            try:
                value = float(getattr(metrics, name) or 0)
            except (TypeError, ValueError):
                value = 0.0
            if value > 0:
                return value
        return 0.0

    def apply_scaling(root):
        try:
            dpi = android_dpi()
            if dpi <= 0:
                return
            want = round(dpi / 72.0, 4)
            have = float(root.tk.call("tk", "scaling"))
            if abs(have - want) > 0.01:
                root.tk.call("tk", "scaling", want)
                jclass("android.util.Log").i(
                    "pyra-native-tk",
                    "Tk scaling %.4f for %d dpi (was %.4f)" % (want, dpi, have))
        except BaseException:
            pass

    def apply(root=None):
        try:
            line = tkfont.nametofont("TkDefaultFont").metrics("linespace")
            need = int(round(line * 1.25))
            style = ttk.Style(root)
            try:
                current = int(float(style.lookup("Treeview", "rowheight") or 0))
            except (TypeError, ValueError):
                current = 0
            if current < need:
                style.configure("Treeview", rowheight=need)
                jclass("android.util.Log").i(
                    "pyra-native-tk", "Treeview rowheight %d px for a %d px line" % (need, line))
        except BaseException:
            pass

    original_init = tk.Tk.__init__

    def init(self, *args, **kwargs):
        original_init(self, *args, **kwargs)
        apply_scaling(self)
        apply(self)

    tk.Tk.__init__ = init
    original_theme = ttk.Style.theme_use

    def theme_use(self, *args, **kwargs):
        result = original_theme(self, *args, **kwargs)
        if args:
            apply(getattr(self, "master", None))
        return result

    ttk.Style.theme_use = theme_use


def run_native_script(run_id, code, filename, files):
    """Only called on SDL's owning thread, after the native library loads."""
    from java import jclass
    saved = {key: sys.modules.pop(key) for key in list(sys.modules)
             if key == "tkinter" or key.startswith("tkinter.")}
    tk = None
    try:
        _native_tk_env(files)
        _load_native_tkinter()
        tk = _load_stdlib_tk(files)
        _install_density_defaults(tk)
        jclass("android.util.Log").i("pyra-native-tk", "Editor run using " + tk.__file__ + ": " + filename)
    except BaseException:
        jclass("android.util.Log").e("pyra-native-tk", traceback.format_exc())
    if tk is None:
        for key in list(sys.modules):
            if key == "tkinter" or key.startswith("tkinter."):
                sys.modules.pop(key)
        sys.modules.update(saved)
        return False  # User code has not run, so fallback is safe.
    try:
        _THREADS[run_id] = threading.get_ident()
        _execute(run_id, code, filename)
        return True
    finally:
        root = getattr(tk, "_default_root", None)
        if root is not None:
            try:
                root.destroy()
            except Exception:
                pass
        for key in list(sys.modules):
            if key == "tkinter" or key.startswith("tkinter."):
                sys.modules.pop(key)
        sys.modules.update(saved)


def native_window_probe(files, native_libs):
    """Debug-only window on SDL's actual UI thread, with no shim calls."""
    import importlib.util
    from java import jclass
    global _NATIVE_LIBS
    _NATIVE_LIBS = native_libs
    _load_native_tkinter()
    runtime_log = jclass("android.util.Log")
    for name in ("TCL_LIBRARY", "TK_LIBRARY", "HOME", "DISPLAY"):
        os.environ[name] = {"TCL_LIBRARY": os.path.join(files, "tcl8.6"),
                            "TK_LIBRARY": os.path.join(files, "tk8.6"),
                            "HOME": files, "DISPLAY": ":0.0"}[name]
    saved = {key: sys.modules.pop(key) for key in list(sys.modules)
             if key == "tkinter" or key.startswith("tkinter.")}
    root = None
    try:
        path = os.path.join(files, "native-tkinter")
        spec = importlib.util.spec_from_file_location("tkinter", os.path.join(path, "__init__.py"),
                                                     submodule_search_locations=[path])
        tk = importlib.util.module_from_spec(spec)
        sys.modules["tkinter"] = tk
        spec.loader.exec_module(tk)
        from tkinter import font, ttk

        class NativePanel(ttk.Frame):
            def __init__(self, master):
                super().__init__(master, padding=20)
                self.phase = 0
                self.bound = tk.StringVar(value="Tap the canvas to test binding")
                title_font = font.Font(root=master, name="PyraProof", family="Helvetica", size=18, weight="bold")
                tk.Label(self, text="Native tkinter", font=title_font).pack(pady=10)
                ttk.Label(self, text="ttk.Frame subclass · PyraProof named font").pack(pady=8)
                self.progress = ttk.Progressbar(self, mode="determinate", maximum=20, length=290)
                self.progress.pack(pady=6)
                self.canvas = tk.Canvas(self, width=320, height=200, background="#f5f4ef")
                self.canvas.pack(pady=12)
                self.canvas.create_arc(12, 22, 148, 145, start=22, extent=230, fill="#d19b48", outline="#1e252a")
                self.polygon = self.canvas.create_polygon(180, 40, 250, 15, 306, 91, 250, 147, fill="#29716a")
                self.image = tk.PhotoImage(master=master, width=36, height=24)
                self.image.put("#27598a", to=(0, 0, 36, 24))
                self.canvas.create_image(155, 173, image=self.image)
                self.canvas.bind("<Button-1>", self.on_tap)
                ttk.Label(self, textvariable=self.bound).pack(pady=6)
                ttk.Button(self, text="Close", command=master.destroy).pack(pady=12)
                self.after(120, self.animate)

            def animate(self):
                self.phase += 1
                self.progress["value"] = self.phase
                self.canvas.move(self.polygon, 0, 1 if self.phase <= 10 else -1)
                if self.phase < 20:
                    self.after(120, self.animate)
                else:
                    runtime_log.i("pyra-native-tk", "after() animation completed 20 frames")

            def on_tap(self, event):
                self.bound.set("Canvas binding fired")
                runtime_log.i("pyra-native-tk", "Canvas binding fired")

        root = tk.Tk()
        root.title("Native Tk proof")
        root.geometry(f"{root.winfo_screenwidth()}x{root.winfo_screenheight()}+0+0")
        panel = NativePanel(root)
        panel.pack(fill="both", expand=True)
        runtime_log.i("pyra-native-tk", f"Native window: {tk.__file__}; Tcl {root.tk.call('info', 'patchlevel')}")
        root.after(2000, lambda: panel.canvas.event_generate("<Button-1>", x=120, y=100))
        root.after(60000, root.destroy)
        root.mainloop()
        runtime_log.i("pyra-native-tk", "Native mainloop returned")
    finally:
        if root is not None:
            try:
                root.destroy()
            except Exception:
                pass
        for key in list(sys.modules):
            if key == "tkinter" or key.startswith("tkinter."):
                sys.modules.pop(key)
        sys.modules.update(saved)


def _native_tk_abi_probe():
    module = _load_native_tkinter()
    detail = f"{module.__spec__.origin}; Tcl {module.TCL_VERSION}, Tk {module.TK_VERSION}"
    from java import jclass
    jclass("android.util.Log").i("pyra-native-tk", detail)
    return detail


def selftest():
    results = {"python": sys.version.split()[0], "checks": []}

    def check(name, fn):
        started = time.time()
        try:
            value = fn()
            results["checks"].append(
                {"name": name, "ok": True, "detail": str(value)[:400],
                 "ms": int((time.time() - started) * 1000)}
            )
        except BaseException as exc:
            results["checks"].append(
                {"name": name, "ok": False,
                 "detail": "%s: %s" % (type(exc).__name__, exc),
                 "ms": int((time.time() - started) * 1000)}
            )

    def hello():
        scope = {}
        exec("print('hello from', __import__('sys').version.split()[0])", scope)
        return "exec ok"

    check("exec", hello)
    check("numpy", lambda: __import__("numpy").__version__)
    check("pandas", lambda: __import__("pandas").__version__)
    check("matplotlib", lambda: __import__("matplotlib").__version__)
    check("pillow", lambda: __import__("PIL").__version__)
    check("requests", lambda: __import__("requests").__version__)
    check("pyflakes", lambda: __import__("pyflakes").__version__)
    check("pycodestyle", lambda: __import__("pycodestyle").__version__)
    check("autopep8", lambda: __import__("autopep8").__version__)
    check("black", lambda: __import__("black").__version__)
    check("isort", lambda: __import__("isort").__version__)
    check("tkinter", lambda: __import__("tkinter").TkVersion)
    if _NATIVE_LIBS and os.path.isfile(os.path.join(_NATIVE_LIBS, "libpyra_tkinter.so")):
        check("Native _tkinter ABI", _native_tk_abi_probe)
    check("ssl", lambda: __import__("ssl").OPENSSL_VERSION)
    check(
        "https",
        lambda: _http_json("https://pypi.org/pypi/pyflakes/json")["info"]["version"],
    )
    check(
        "lint",
        lambda: "%d findings: %s"
        % (
            len(json.loads(lint("import os\nprint(undefined_name)\n"))),
            ", ".join(
                f["code"] for f in json.loads(lint("import os\nprint(undefined_name)\n"))
            ),
        ),
    )
    check(
        "format",
        lambda: format_code("x=1\ndef  g( a,b ):\n  return a+b\n").replace("\n", "\\n"),
    )
    return json.dumps(results)
