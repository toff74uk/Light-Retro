import json
import pathlib
import plistlib
import re
import subprocess
import sys


def validate_build_version(info, bundle):
    version = info.get('CFBundleVersion')
    if not isinstance(version, str) or not re.fullmatch(r'[0-9]+(?:\.[0-9]+){0,2}', version):
        raise ValueError(
            f'{bundle}: CFBundleVersion must be a non-empty string of one to three '
            f'period-separated integers; got {version!r} ({type(version).__name__}).'
        )


def validate_app_sdk(info):
    sdk = info.get('DTSDKName', '')
    match = re.fullmatch(r'iphoneos([0-9]+)(?:\.[0-9]+)*', sdk)
    if not match or int(match[1]) < 27:
        raise ValueError(f'The app must be built with the iOS 27 SDK or later; found {sdk!r}.')


def validate_exports(name, required, symbols):
    # Mach-O prefixes each C export with an underscore. Reject a complete
    # looking framework if RetroEngine would fail its first dlsym pass.
    exported = {symbol.strip().removeprefix('_') for symbol in symbols.splitlines()}
    missing = required - exported
    if missing:
        raise ValueError(f"{name} is missing {', '.join(sorted(missing))}")


def verify_bundle(app, signed=False):
    root = pathlib.Path(__file__).resolve().parents[1]
    app_info = plistlib.loads((app / 'Info.plist').read_bytes())
    validate_build_version(app_info, app.name)
    validate_app_sdk(app_info)
    engine = (root / 'LightRetro/Emulation/RetroEngine.mm').read_text()
    required = {'retro_' + name for name in re.findall(r'\bLOAD\((\w+)\);', engine)}
    assert 'retro_run' in required and 'retro_load_game' in required
    for core in json.loads((root / 'ci/cores.json').read_text()):
        name = core['name']
        fw = app / 'Frameworks' / f'{name}.framework'
        assert (fw / name).is_file(), f'Missing engine: {name}'
        info = plistlib.loads((fw / 'Info.plist').read_bytes())
        validate_build_version(info, fw.name)
        assert info['CFBundleExecutable'] == name
        result = subprocess.check_output(['lipo', '-archs', str(fw / name)], text=True).strip()
        assert result == 'arm64', result
        if name in {'puae', 'vice_x64', 'b2', 'mgba'}:
            exports = subprocess.check_output(['xcrun', 'nm', '-gUj', str(fw / name)], text=True)
            validate_exports(name, required, exports)
            source = app / 'Licenses' / f'{name}-SOURCE.txt'
            assert core['commit'] in source.read_text(), f'Missing source notice for {name}'
        if signed:
            subprocess.run(['codesign', '--verify', '--strict', str(fw)], check=True)
    catalogue = app / 'Catalogue'
    assert len(json.loads((catalogue / 'mame-titles.json').read_text())) == 31122, 'Missing Android MAME names'
    assert len(json.loads((catalogue / 'fbneo-titles.json').read_text())) == 8436, 'Missing Android FBNeo names'
    discs = json.loads((catalogue / 'arcade-discs.json').read_text())
    assert 'cap-33s-2' in discs['sfiii3']['discs'] and 'sfrush' in discs['sfrush']['discs'], 'Missing MAME CHD data'
    boards = json.loads((catalogue / 'fbneo-boards.json').read_text())
    assert len(set().union(*boards.values())) == 1839, 'Missing Android FBNeo routing data'
    assert len(json.loads((catalogue / 'collections.json').read_text())) == 11, 'Missing arcade, SNES or Mega Drive curated collections'
    assert (app / 'PrivacyInfo.xcprivacy').is_file(), 'Missing privacy manifest'
    assert (app / 'Licenses').is_dir(), 'Missing licences'
    if signed:
        subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
    print(f"Verified app SDK {app_info['DTSDKName']}, bundle versions, every bundled iPhone engine, privacy manifest and licence folder.")


if __name__ == '__main__':
    verify_bundle(pathlib.Path(sys.argv[1]), signed='--signed' in sys.argv)
