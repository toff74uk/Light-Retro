"""Warm an evicted cache from this repository's previously verified unsigned build.

Run 45854763070 on main at 33858b90cf86e586dcacde8ef83a867b93d1abfa.
Only restore the exact engine recipe and Xcode version that produced that
archive. Expired or unavailable artifacts fall back to building pinned source.
"""
import hashlib
import json
import pathlib
import plistlib
import shutil
import subprocess
import sys
import tempfile
import zipfile

from core_cache_key import fingerprint

ROOT = pathlib.Path(__file__).resolve().parents[1]
ARCHIVES = {
    'mamearcade': (15135885847, '9cd88343b60cc165fb1a4e6f54dbb1a0c6a2d7bd8d013ad6c7b81e790bbcef9f',
                   'b5a8fc78710e9917ad6df2e25d6b1387b4a05f70c2f0509bd7dc8d51dfb17413'),
    'fbneo': (15135421985, '36cf16ce761cbfe6fc76efe92dd364eea9c29d4aa72aeb420ea530a966541deb',
              '52dcde25f16b9a8d0887b1c72e3f60cb000c58340ed7430616f5ee9db1601ab3')
}


def unpack(archive, digest, name, output):
    checksum = hashlib.sha256()
    with archive.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            checksum.update(chunk)
    if checksum.hexdigest() != digest:
        raise ValueError('Unexpected archive digest')
    with zipfile.ZipFile(archive) as bundle:
        info = bundle.read('Info.plist')
        if plistlib.loads(info).get('CFBundleExecutable') != name:
            raise ValueError('Wrong framework')
        output.mkdir()
        (output / 'Info.plist').write_bytes(info)
        with bundle.open(name) as source, (output / name).open('wb') as binary:
            shutil.copyfileobj(source, binary)
        (output / name).chmod(0o755)


def restore(name):
    targets = json.loads((ROOT / 'ci/cores.json').read_text())
    core = next(c for c in targets if c['name'] == name)
    archive_id, digest, expected = ARCHIVES[name]
    xcode = subprocess.check_output(['xcodebuild', '-version'], text=True)
    if fingerprint(core, ROOT, xcode) != expected:
        return False
    directory = ROOT / 'Frameworks'
    directory.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=directory) as temp:
        archive = pathlib.Path(temp) / 'core.zip'
        target = pathlib.Path(temp) / (name + '.framework')
        with archive.open('wb') as out:
            subprocess.run(['gh', 'api', f'repos/toff74uk/Light-Retro/actions/artifacts/{archive_id}/zip'],
                           stdout=out, timeout=120, check=True)
        unpack(archive, digest, name, target)
        subprocess.run(['lipo', target / name, '-verify_arch', 'arm64'], check=True)
        target.rename(directory / target.name)
    return True


if __name__ == '__main__':
    try:
        restored = restore(sys.argv[1])
    except (OSError, ValueError, KeyError, zipfile.BadZipFile, subprocess.SubprocessError) as exc:
        print(f'Archive unavailable ({type(exc).__name__}). Rebuilding from pinned source.', file=sys.stderr)
        restored = False
    print('restored=' + str(restored).lower())
