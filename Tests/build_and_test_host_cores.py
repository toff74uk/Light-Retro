"""Build the pinned computer, handheld and Sega cores on Linux in a temporary tree."""
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
NAMES = ('puae', 'vice_x64', 'b2', 'mgba', 'genesis_plus_gx')


def check_no_firmware(name, source, binary):
    if name not in ('b2', 'vice_x64'):
        return
    if name == 'b2':
        headers = [source / 'src/libretro/roms.hpp']
    else:
        directory = source / 'include/embedded'
        headers = list(directory.glob('c64*.h')) + list(directory.glob('drive*.h'))
    library = binary.read_bytes()
    checked = 0
    for header in headers:
        for initializer in re.findall(r'\{([^{}]*)\}', header.read_text(errors='replace')):
            data = bytes(int(b, 16) for b in re.findall(r'0x([A-Fa-f0-9]{2})', initializer))
            if len(data) < 4096:
                continue
            if data in library:
                raise RuntimeError(f'Unexpected embedded firmware from {header.name}')
            checked += 1
    if checked < 4:
        raise RuntimeError(f'Check firmware header layout for {name}')
    print(f'Checked {checked} excluded {name} firmware images.')


def build(core, folder):
    name = core['name']
    src = folder / name
    subprocess.run(['git', 'init', '-q', src], check=True)

    def run(*args, cwd=src):
        subprocess.run(args, cwd=cwd, check=True)

    run('git', 'fetch', '--depth', '1', core['repo'], core['commit'])
    run('git', 'checkout', '-q', '--detach', core['commit'])
    for patch in core.get('patches', []):
        run('git', 'apply', ROOT / patch)
    cwd = src / core['directory']
    if name == 'mgba':
        run('cmake', '-S', '.', '-B', 'build', '-DLIBMGBA_ONLY=ON',
            '-DBUILD_LIBRETRO=ON', '-DSKIP_LIBRARY=ON', '-DCMAKE_BUILD_TYPE=Release')
        run('cmake', '--build', 'build', '--target', 'mgba_libretro', '--parallel', '2')
        cwd = src / 'build'
    else:
        run('make', '-j2', '-f', core['makefile'], 'platform=unix',
            *core.get('make_args', []), cwd=cwd)
    binary = cwd / f'{name}_libretro.so'
    check_no_firmware(name, src, binary)
    return binary


if __name__ == '__main__':
    if not sys.platform.startswith('linux'):
        raise SystemExit('Run the host build on Linux. For iOS, use ci/build_core.py on macOS.')
    catalog = {c['name']: c for c in json.loads((ROOT / 'ci/cores.json').read_text())}
    with tempfile.TemporaryDirectory() as directory:
        binaries = [build(catalog[name], Path(directory)) for name in NAMES]
        subprocess.run([sys.executable, ROOT / 'Tests/run_core_smoke.py', *binaries], check=True)
