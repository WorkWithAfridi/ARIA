"""Packs `build/web` for a host whose cache headers we cannot set.

    python tool/package_web.py [build/web] [build/web-dist]

GitHub Pages lets browsers keep every file for ten minutes, each on its own
clock. With fixed names a returning visitor could run an old app with a new
core. So everything the app loads goes into `v/<hash of the contents>/`, and
only `index.html` keeps its address and says which folder to use
(docs/WEB.md). Debug files (`*.map`, `*.symbols`) are left out.
"""
import hashlib
import shutil
import sys
from pathlib import Path

source = Path(sys.argv[1] if len(sys.argv) > 1 else 'build/web')
target = Path(sys.argv[2] if len(sys.argv) > 2 else 'build/web-dist')

# Fetched by the browser or the host by these names, and harmless when stale.
FIXED = {'index.html', 'manifest.json', 'favicon.png', 'version.json'}
SKIP = {'.last_build_id', 'flutter_service_worker.js'}

for required in ('index.html', 'main.dart.js', 'core/aria-core.js'):
    if not (source / required).is_file():
        sys.exit(f'{source / required} is missing. Build it first (docs/WEB.md).')
if target.exists():
    if not (target / 'index.html').is_file():
        sys.exit(f'{target} is not an earlier package; not replacing it.')
    shutil.rmtree(target)

files = sorted(
    (path.relative_to(source).as_posix(), path)
    for path in source.rglob('*')
    if path.is_file()
    and path.suffix not in ('.map', '.symbols')
    and path.relative_to(source).as_posix() not in SKIP
)
digest = hashlib.sha256()
for name, path in files:
    digest.update(name.encode() + b'\0')
    digest.update(hashlib.sha256(path.read_bytes()).digest())
base = f'v/{digest.hexdigest()[:12]}/'

for name, path in files:
    fixed = name in FIXED or name.startswith('icons/')
    # The app reads version.json from its own folder first.
    homes = [name] if fixed else [base + name]
    if name == 'version.json':
        homes.append(base + name)
    for home in homes:
        (target / home).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, target / home)

page = (target / 'index.html').read_text(encoding='utf-8')
for old, new in (
    ("window.ariaBase = '';", f"window.ariaBase = '{base}';"),
    ('src="aria_fetch.js"', f'src="{base}aria_fetch.js"'),
    ('src="flutter_bootstrap.js"', f'src="{base}flutter_bootstrap.js"'),
):
    if page.count(old) != 1:
        sys.exit(f'index.html should contain {old} once.')
    page = page.replace(old, new)
(target / 'index.html').write_text(page, encoding='utf-8', newline='\n')

size = sum(p.stat().st_size for p in target.rglob('*') if p.is_file())
print(f'{target}: {base} ({size / 1e6:.1f} MB)')
