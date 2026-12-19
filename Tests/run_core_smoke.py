"""Exercise host-built libretro libraries without requiring game or BIOS files.

Pass puae, vice_x64, b2 and mgba host libraries, optionally followed by Genesis Plus GX.
Run only against local builds of the pinned sources with the app patches.
"""
from pathlib import Path
import argparse
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def fixtures(folder):
    bios = folder / 'BIOS'
    bios.mkdir()
    (folder / 'Saves').mkdir()
    for name, size in [
        ('os12.rom', 16384), ('basic2.rom', 16384), ('dfs1770.rom', 16384),
        ('basic-901226-01.bin', 8192), ('kernal-901227-03.bin', 8192),
        ('chargen-901225-01.bin', 4096), ('dos1541ii-251968-03.bin', 16384)
    ]:
        data = bytearray(size)
        if name.startswith(('os', 'kernal', 'dos')):
            # A 6502 JMP-to-self at the reset vector. No machine firmware.
            data[0:3] = bytes([0x4C, 0, 256 - size // 256])
            data[-4:-2] = data[1:3]
        (bios / name).write_bytes(data)
    for ext, size in [('ssd', 204800), ('dsd', 409600), ('d64', 174848), ('adf', 901120),
                      ('gb', 32768), ('gbc', 32768), ('gba', 524288),
                      ('sms', 32768), ('gg', 32768), ('sg', 32768)]:
        data = bytearray(size)
        if ext in ('gb', 'gbc'):
            data[0x100:0x102] = bytes.fromhex("18fe")  # JR to self
            data[0x104:0x108] = bytes.fromhex("ceed6666")  # Core identification magic
            if ext == 'gbc':
                data[0x143] = 0xc0
        if ext == 'gba':
            data[0:4] = bytes.fromhex("feffffea")  # ARM branch to self
            data[0xb2] = 0x96
        if ext in ('sms', 'gg', 'sg'):
            data[:3] = bytes([0xc3, 0, 0])  # Z80 JP to self
            if ext != 'sg':
                data[0x7ff0:0x7ff8] = b'TMR SEGA'
                data[-1] = 0x6c if ext == 'gg' else 0x4c
        if ext == 'd64':
            data[0x16500:0x16504] = bytes([18, 1, 65, 0])
            data[0x16600:0x16602] = bytes([0, 255])
        (folder / f'blank.{ext}').write_bytes(data)
        if ext in ('adf', 'd64'):
            (folder / f'second.{ext}').write_bytes(data)
            (folder / f'{ext}.m3u').write_text(f'blank.{ext}|Boot\nsecond.{ext}|Next side\n')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ['puae', 'vice_x64', 'b2', 'mgba']:
        parser.add_argument(name, type=Path)
    parser.add_argument('genesis_plus_gx', type=Path, nargs='?')
    cores = parser.parse_args()
    with tempfile.TemporaryDirectory() as temp:
        folder = Path(temp)
        program = folder / 'core-smoke'
        fixtures(folder)
        command = ['c++', '-std=c++17', '-Wall', '-Wextra',
                   '-I', ROOT / 'LightRetro/Emulation', ROOT / 'Tests/core_smoke.cpp', '-o', program]
        if sys.platform.startswith('linux'):
            command.append('-ldl')
        subprocess.run(command, check=True)
        tests = [(cores.puae, ['blank.adf', 'adf.m3u']),
                 (cores.vice_x64, ['blank.d64', 'd64.m3u']),
                 (cores.b2, ['blank.ssd', 'blank.dsd']),
                 (cores.mgba, ['blank.gb', 'blank.gbc', 'blank.gba'])]
        if cores.genesis_plus_gx:
            tests.append((cores.genesis_plus_gx, ['blank.sms', 'blank.gg', 'blank.sg']))
        for core, files in tests:
            for name in files:
                args = [program, core.resolve(), folder / 'BIOS', folder / 'Saves', folder / name]
                result = subprocess.run(args, cwd=folder, capture_output=True, timeout=30)
                output = result.stdout.decode(errors='replace')
                lines = [line for line in output.splitlines() if 'SMOKE ' in line]
                if result.returncode or not lines:
                    print(result.stderr.decode(errors='replace')[-3000:], file=sys.stderr)
                    raise SystemExit(f'{name} failed at step {result.returncode}')
                print(name, lines[-1].split('SMOKE ')[-1])


if __name__ == '__main__':
    main()
