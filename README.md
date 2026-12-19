# Light Retro for iPhone

Native SwiftUI + libretro port (iOS 17 or newer) of Light Retro Android 2.10. The workflow checks native builds and simulator UI. Game compatibility still needs physical-device testing.

[![Build iPhone app](https://github.com/toff74uk/Light-Retro/actions/workflows/ios.yml/badge.svg)](https://github.com/toff74uk/Light-Retro/actions/workflows/ios.yml)

**Start here: [Apple setup and TestFlight](START-HERE-iPhone.md).** No Mac is needed to use the GitHub build workflow.

## Version 0.4 on iPhone

**Settings.** Both iPhone apps start with Appearance, Profiles, Customise browsing, Screensaver and Folder setup. The next three tools are app-specific. Updates and About finish the grid. Appearance and Customise browsing keep a draft until you choose Save. Cancel or going back discards the draft. Appearance has a live preview, a text contrast check and a reset that only takes effect on Save. In Customise browsing, use the arrows or hold a row to move a system. Screensaver timing applies immediately. Profiles here keep games and progress separate for each player.

**Portrait play.** The game starts inside the iPhone safe area, below the notch or Dynamic Island. A separate row holds system keys and menu actions. The main controls sit near the bottom, clear of the home indicator. In **Controls**, try D-pad for platform games or continuous finger movement for shooters. Choose action buttons on the left or right, raise the controls and enlarge the buttons. A new profile follows its navigation handedness until you choose a side. Arcade button counts are remembered per game.

**While playing.** Use **Settings** to see the time of each save, change disks or turn on muted 2× fast-forward. Actual speed depends on the phone and game. Tap the 2× indicator to return to normal. The app asks before overwriting a manual save. **Exit** protects the automatic resume point if you have not decided whether to resume yet.

| System | Files to try | Setup |
| --- | --- | --- |
| Amiga | ADF, ADZ, DMS, FDI, LHA | Try an A500 disk first. Some games need the corresponding Kickstart. Use Keys for text and Mouse for the touchpad. |
| Commodore 64 | D64, PRG, T64, TAP, CRT | Import the machine and drive ROMs. Use Ports if the stick does not respond. Other drive types may require additional firmware. |
| BBC Micro Model B | SSD, DSD | Import OS 1.2, BASIC II and 1770 DFS. Start with a bootable disk. Use Keys → Fn for Shift + Break. Experimental, with disk saves only. |
| Game Boy, Colour and Advance | GB, GBC, GBA | Advance has dedicated shoulder controls. |
| Master System, Game Gear and SG-1000 | SMS, GG, SG | Two face buttons. Master System has a Pause key. |

Use **Settings → BIOS & resources** to check names and sizes, then import your own firmware. No commercial ROMs are supplied. For named folders use **Amiga**, **C64** and **BBC Micro**. Pick the system explicitly for ambiguous files, especially LHA, TAP and CRT.

For multiple Amiga or C64 disks, link the whole folder. Put a plain UTF-8 M3U alongside the disks, one relative filename per line, optionally followed by a vertical bar and a label. Open the playlist once, then change disks in **Settings**. The app uses per-player working copies in the game's Saves folder. Back up the whole folder, including Disks. Replacing an original does not overwrite an existing working copy.

See [core sources and test notes](docs/COMPUTER-AND-HANDHELD-CORES.md) for the host checks and their limitations.

## Included

- Android-style three-column landscape library: systems, categories, compact game grid, selected-game artwork and details. Adaptive portrait layout, 32 colours, strength/brightness, dark text, left-handed navigation, full-screen settings tiles and idle logo/clock.
- A prominent **Add folder** action, recursive subfolder scans, automatic system detection or a system override, and persistent bookmarks for local storage, USB and available file providers. Individual files can still be imported. Single-ROM console ZIPs are safely unpacked temporarily; arcade ZIPs stay intact. CD games use linked folders to preserve tracks.
- The Android MAME (31,122 names) and FBNeo (8,436 names) catalogues, curated arcade/SNES collections, cleaned console names, manual name matching and edits. Scans read `gamelist.xml` titles, descriptions, year, maker and image paths. Original filenames and save identities are preserved.
- Local covers beside ROMs or in `covers`, `images` or `artwork` folders; manual cover choice; optional Libretro artwork downloads with bounded caching and system-logo fallback.
- Search, favourites, recent games and player profiles. Battery saves and three manual save-state slots are isolated per player and game. Automatic states are saved on Save & Exit and when the app becomes inactive; resume is offered next time.
- Touch controls, up to four extended game controllers, controller navigation in the game library, controller test and an in-game pause shortcut (L1 + R1 + Start).
- MAME 0.289, Nintendo 64, NES, SNES, Mega Drive, PC Engine, PC Engine CD and FBNeo engines built from pinned source for arm64 iOS, bundled and signed with the application. No runtime core downloads or JIT.
- BIOS import, offline local games, open-source notices and automatic build checks.

## Current limits

SCUMM is deferred. MAME uses the same pinned 0.289 source as Android, with its portable C backend. N64 uses Mupen64Plus-Next, cached CPU interpretation and GLideN64 through an OpenGL ES 3 framebuffer. Both cores have passed native compilation and signed TestFlight upload; game compatibility still needs device tests. Automatic arcade folders use MAME when a matching CHD is found in the game or parent set subfolder. Start the ZIP. The in-game Settings panel’s Check game files action lists the expected discs, checks v4/v5 disc header IDs and checks the BIOS in the three Street Fighter III parent ZIPs. Explicit FBNeo entries with a MAME disc definition also offer Play with MAME. N64 and demanding arcade games may run slowly without JIT.

Android app launching and APK updates do not apply to iOS; updates use TestFlight. Settings tiles and the library accept controllers; detail forms and Files pickers use touch. The touch surface accepts a joystick, continuous mode or D-pad alongside multitouch action keys. Digital games receive eight-way directions. Console face layouts include the Mega Drive three- and six-button layouts and the N64 analogue stick, Z and C buttons. During gameplay, **Controls** holds touch visibility, joypad and layout settings (including automatic or 2–6 buttons for MAME and FBNeo). **Settings** pauses the game and holds manual save/load and emulator options. **Exit** returns to the library after confirmation and keeps a separate automatic resume point when supported. Each profile remembers the arcade button-count choice by set name, including games in shared folders. Linked cloud/NAS folders require the provider to make the files available locally; this is not a UPnP client. Emulator performance, audio routing, drive permissions and game compatibility need physical iPhone testing.

No commercial ROMs, BIOS images or personal credentials are included. The application makes no analytics, account or game-upload requests. Optional cover requests send system/title candidates to `thumbnails.libretro.com`; no ROM bytes are uploaded. Disable downloads in Artwork & descriptions for local/cached artwork only. Uninstalling the app removes local games and saves; back up **Files → On My iPhone → Light Retro → Saves**.

## Build

Every push runs library/scanner/metadata/migration, archive safety and audio/video regression tests, compiles the iPhone application, runs native simulator UI checks in portrait and landscape, builds the eleven emulator cores from pinned source, then verifies a complete unsigned bundle. Feature branches do not upload to Apple. If a cache has expired, the two expensive arcade engines can be restored from the previous verified main build when their pinned inputs, Xcode version and archive hash match. Otherwise they rebuild from source.

The application, bundle verification and TestFlight archive use Xcode 27.2 and the iOS 27.2 SDK on an Apple Silicon runner. UI tests run on the iOS 27.2 simulator. The minimum supported iOS version remains 17.0. Emulator frameworks retain their tested Xcode 26 toolchain and cache; the final app bundle must report an iOS 27 or newer SDK before upload.

For a local Apple Silicon Mac build, install Xcode 26, Xcode 27.2 and XcodeGen. Build the engines with Xcode 26, then select Xcode 27.2 for the application:

```sh
bash ci/select_xcode.sh
python3 ci/build_core.py fceumm
python3 ci/build_core.py snes9x
python3 ci/build_core.py genesis_plus_gx
python3 ci/build_core.py mednafen_pce_fast
python3 ci/build_core.py fbneo
python3 ci/build_core.py mamearcade
python3 ci/build_core.py mupen64plus_next
python3 ci/build_core.py puae
python3 ci/build_core.py vice_x64
python3 ci/build_core.py b2
python3 ci/build_core.py mgba
export DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer
INCLUDE_CORES=1 BUNDLE_ID=com.lightretro.app BUILD_NUMBER=1 python3 ci/generate_project.py
open -a /Applications/Xcode_27.2.app LightRetro.xcodeproj
```

Select your Apple team in Xcode before installing on a device. `INCLUDE_CORES=1` is mandatory for a playable build. Omitting it is only for compiling frontend changes; it does not produce a playable app. Core frameworks are device-only arm64, not simulator binaries.

Application source is GPL-3.0-or-later. Core and artwork licences are separate, with notices in `LightRetro/Resources/Licenses` and pinned corresponding source in `ci/cores.json`. Several cores have non-commercial restrictions; this beta is not a paid product. Public App Store release and broader distribution require a separate licence/review assessment. See [port notes](docs/PORT-NOTES.md).

## MAME and N64 checks

- MAME: link the whole ROM folder, preserving parent/BIOS ZIPs and `game/game.chd` companions. Launch the matching game ZIP. Test a small 2D game first, then a vertical game and a CHD game. Check Coin/Start and rotation. Some games cannot save states; exiting still lets the core flush its own NVRAM.
- N64: add `.z64`, `.v64` or `.n64` files, or ZIPs containing exactly one supported ROM. Test left-stick movement, right-stick C directions, left trigger Z, physical A (N64 A), physical X (N64 B), shoulders and Start. On touch controls, the STICK/D-PAD button switches the left control.
- Test pause/resume, save/load, background/foreground, portrait/landscape, disconnect/reconnect and four-player inputs on device. Check a second player profile retains independent saves.
- The first complete MAME build may take hours; CI allows six hours and caches the resulting framework.

## Folder setup

On the library screen, tap **Add folder**, choose automatic detection or a specific system, then **Choose folder…**. Select the directory in Files and tap **Open**. A top-level `ROMs` folder can contain `MAME`, `FBNeo`, `NES`, `N64`, `SNES`, `Mega Drive`, `PC Engine` and `PCE CD` subfolders. Automatic scans route arcade archives by their original set names, including unlabelled ZIPs. The 1,839 sets on Android’s preferred list use FBNeo. Other arcade sets use MAME. Choosing FBNeo explicitly filters a folder or file import to that same list. Choosing MAME explicitly keeps the whole arcade collection on MAME. FBNeo has filters for CPS-1, CPS-2, CPS-3, Neo Geo and Other. Each library page holds up to 200 games in either tile size. Unlabelled `.bin` files are intentionally not guessed.

Local artwork can be `sf2.png` beside `sf2.zip`, or `covers/sf2.png`. Existing relative `gamelist.xml` image paths must stay within the selected folder. Rescan in **Settings → Folder setup** after adding ROMs. Missing drives do not delete library entries. Hold a tile and open **Names, artwork & details** to correct a name or pick a cover. These edits do not rename the ROM. Automatic console naming relies on descriptive filenames or gamelist metadata; it is not a checksum identification service.
