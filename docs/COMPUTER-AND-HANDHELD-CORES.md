# Home computer and Game Boy engines

These are libretro libraries built from the revisions in [cores.json](../ci/cores.json).
Each target is a separate arm64 framework. The package check inspects the exported
functions required by the app and checks the revision in its licence notice.

| Target | Systems | Source and local changes |
| --- | --- | --- |
| `puae` | Amiga | [PUAE](https://github.com/libretro/libretro-uae) uses the upstream AROS fallback when a matching Kickstart is unavailable. Some games need the original Kickstart. |
| `vice_x64` | Commodore 64 | [VICE](https://github.com/libretro/vice-libretro) x64 with the built-in machine and drive firmware excluded. Load user firmware from the app’s BIOS directory. The standard disk drive is a 1541-II. |
| `b2` | BBC Micro Model B | [b2](https://github.com/zoltanvb/b2-libretro) with an Acorn 1770 controller and user-supplied ROMs. The patch verifies disk opening, clears input on restart and releases the machine on exit. Save states are unavailable. |
| `genesis_plus_gx` | Master System, Game Gear, SG-1000 | Reuses the existing [Genesis Plus GX](https://github.com/libretro/Genesis-Plus-GX) build. |
| `mgba` | Game Boy, Game Boy Colour and Game Boy Advance | [mGBA](https://github.com/libretro/mgba) builds both processors with CMake. A small patch prevents its macOS deployment setting from overriding the iOS target. |

The [firmware checklist](../LightRetro/Core/Firmware.swift) defines the names
and sizes used by the app. It cannot verify that a file of the right size
contains valid firmware. No retail games are required for the tests below.

## Repeat the host tests

For a Linux check, use Python 3.9+, a C++17 compiler, Make, CMake and zlib
development headers. In a clean checkout, the following builds pinned host
libraries inside a temporary directory and runs the integration tests.

```sh
python3 Tests/build_and_test_host_cores.py
```

For existing host builds, pass their paths directly.

```sh
python3 Tests/run_core_smoke.py /path/puae_libretro.so /path/vice_x64_libretro.so /path/b2_libretro.so /path/mgba_libretro.so /path/genesis_plus_gx_libretro.so
```

The test creates temporary blank disks, short looping CPU instructions and
synthetic firmware. It checks the libretro entry points, loads content, exercises
keyboard input on computers, receives audio and video, swaps both sides of
Amiga and C64 playlists, round-trips states where implemented and verifies
frames after reset. It covers SSD, DSD, D64, ADF, two M3U playlists, GB, GBC, GBA,
SMS, GG and SG. The source checks also compare the compiled libraries against the ROM
data excluded by the BBC and C64 patches.

These tests cannot establish compatibility with individual games or replace
Apple framework, signing and physical-device checks. On an iPhone, verify
keyboard and controller mapping, PAL timing and audio, disk persistence,
switching profiles and returning from the background with your own files.
