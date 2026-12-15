"""Build import suggestions from download rankings and real wheel contents."""
import ast
import concurrent.futures
import tarfile
import gzip
import io
import json
import re
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

RANKING = 'https://hugovk.github.io/top-pypi-packages/top-pypi-packages-30-days.min.json'
HEAD = 160
WHEEL_LIMIT = 8 * 1024 * 1024


def read(url, limit):
    with urllib.request.urlopen(url, timeout=9) as response:
        payload = response.read(limit + 1)
    if len(payload) > limit:
        raise ValueError('asset exceeds size limit')
    return payload


def resolve(row):
    name = row['project']
    try:
        package = json.loads(read('https://pypi.org/pypi/' + urllib.parse.quote(name) + '/json', 8_000_000))
        wheels = [w for w in package['urls'] if w['packagetype'] == 'bdist_wheel' and not w.get('yanked')
                  and w['size'] <= WHEEL_LIMIT and urllib.parse.urlparse(w['url']).hostname == 'files.pythonhosted.org']
        wheel = min(wheels, key=lambda w: (not w['filename'].endswith('-none-any.whl'), w['size']))
        with zipfile.ZipFile(io.BytesIO(read(wheel['url'], WHEEL_LIMIT))) as z:
            names = z.namelist()
            modules = {m.group(1) for n in names if (m := re.fullmatch(r'([A-Za-z][\w]*)/(?:__init__\.py)', n))}
            modules.update(m.group(1) for n in names if (m := re.fullmatch(r'([A-Za-z][\w]*)\.py', n)))
            for n in names:
                if n.endswith('.dist-info/top_level.txt') and z.getinfo(n).file_size < 100_000:
                    modules.update(m for m in z.read(n).decode().splitlines() if m.isidentifier() and not m.startswith('_'))
            modules -= {'tests', 'test', 'setup', 'docs', 'examples'}
        return [{"module": m, "project": name, "downloads": row['download_count'],
                 "wheel": wheel['filename']} for m in sorted(modules)]
    except (OSError, ValueError, KeyError, zipfile.BadZipFile):
        return []


def stdlib_exports():
    """Indexes literal __all__ in the source of the bundled CPython version."""
    url = 'https://www.python.org/ftp/python/3.12.15/Python-3.12.15.tgz'
    out = {}
    with tarfile.open(fileobj=io.BytesIO(read(url, 40_000_000)), mode='r:gz') as archive:
        for member in archive:
            match = re.fullmatch(r'Python-3\.12\.15/Lib/([A-Za-z]\w*)(?:/__init__)?\.py', member.name)
            if not match or not member.isfile() or member.size > 2_000_000:
                continue
            try:
                tree = ast.parse(archive.extractfile(member).read())
            except (SyntaxError, ValueError):
                continue
            for node in tree.body:
                if not isinstance(node, ast.Assign) or not any(isinstance(t, ast.Name) and t.id == '__all__' for t in node.targets):
                    continue
                try:
                    names = ast.literal_eval(node.value)
                    if isinstance(names, (list, tuple)) and all(isinstance(n, str) for n in names):
                        out[match.group(1)] = sorted(set(n for n in names if n.isidentifier() and not n.startswith('_')))
                except (SyntaxError, ValueError, TypeError):
                    pass
    return out


def main():
    ranking = json.loads(read(RANKING, 4_000_000))
    rows = ranking['rows']
    result = {"source": RANKING, "data_source": ranking['source'], "last_update": ranking['last_update'],
              "project_count": len(rows), "head_limit": HEAD, "imports": [],
              "stdlib_version": "3.12.15", "stdlib_exports": stdlib_exports()}
    seen = set()
    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
        for mapping in pool.map(resolve, rows[:HEAD]):
            for row in mapping:
                if row['module'] not in seen:
                    result['imports'].append(row)
                    seen.add(row['module'])
    assert len(result['imports']) >= 30, 'too few verified module names'
    target = Path(__file__).resolve().parents[1]/'assets'/'import_catalog.json.gz'
    target.write_bytes(gzip.compress(json.dumps(result, separators=(',', ':')).encode(), mtime=0))
    print(result['last_update'], len(rows), len(seen), len(result['stdlib_exports']), target.stat().st_size)


if __name__ == '__main__':
    main()
