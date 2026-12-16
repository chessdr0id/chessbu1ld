# chessbu1ld

## first: what's chessdr0id?

chessdr0id is an Android recovery-installable system customization package that directly modifies the system partition.

the name was inspired by **[checkra1n](https://checkra.in)**.

## second: what's chessbu1ld?

chessbu1ld is the build system used by chessdr0id. it automatically compiles binaries and prepares other components for the target device architecture.

### how it works

to build chessdr0id for a specific device:

    ./build.sh <device>

chessbu1ld locates `<device>/chess.sh` and executes the device-specific build script.

to verify the build environment and toolchain:

    ./build.sh --doctor

2.0 (Gambit) targets Android 8.0–8.1 (API 26–27); official and unofficial
LineageOS 15.1 builds are accepted. The legacy `chessmngr` CLI and `chessdbg`
helper were removed; `ChessManager` is the management UI.

### supported build hosts

- x86_64 Linux
- ARM64 Android (Termux)

the build uses the Java app/overlay toolchain (no NDK or C compiler required).
host tools: `bash`, `zip`, `unzip`, `magick`, `aapt2`, `javac`, `d8`,
`apksigner`, `keytool`, and `sha256sum`.

### theme overlays

the builder creates RRO overlays for `com.android.systemui` and bundles them into
`/system/overlay` (the recovery installer only copies them; the APKs are built on
the host during `./build.sh`).

- disabled by default; use `--build-overlays` (alias `--theme`) to compile and
  bundle them on the host; `--no-theme` keeps them out
- dependencies: `aapt2`, `apksigner`, `keytool`, plus `android.jar`
- `android.jar` (API 26/27, plus legacy 24/25) is downloaded from Google on the
  first app/theme build and cached in `temp/framework/`; set `CHESS_ANDROID_JAR`
  to use a local copy
- the signing key is generated automatically at `temp/keystore/chessdr0id.jks`
- override with `CHESS_KEYSTORE`, `CHESS_KEYSTORE_PASS`, and `CHESS_KEY_ALIAS`
- styles live in `overlays/systemui/res/values/theme.xml` (clock size/padding,
  battery and status bar icon sizes); add new overlay directories with an
  `AndroidManifest.xml` plus `res/` to bundle more

on Android 8.0/8.1 the clock position (left/center/right) and seconds are runtime
settings, not overlay resources; overlays can change the clock size/color/padding
and the status bar icon dimensions.

### ChessManager app

every build compiles the Java `ChessManager` app from the sibling repository
`../android_packages_apps_ChessManager` and bundles it as
`/system/app/ChessManager/ChessManager.apk`:

    git clone https://github.com/chessdr0id/chessbu1ld
    git clone https://github.com/chessdr0id/android_packages_apps_ChessManager
    cd chessbu1ld
    ./build.sh harpia

the app is compiled with `aapt2`, `javac`, `d8` and signed with its own keystore.
the first build asks interactively:

    Insert keystore for signing ChessManager.apk: (temp/keystore/chessmanager.jks)
    Keystore password:

press Enter to use/generate `temp/keystore/chessmanager.jks`, or type the path to
an existing `.jks`. the key alias is detected from the keystore when
`CHESS_APP_KEY_ALIAS` / `--app-key-alias` is not set.

- non-interactive builds: `--app-keystore <file.jks>` and
  `CHESS_APP_KEYSTORE_PASS=<password>` (plus `--app-key-alias <alias>` if needed)
- `--app-src <dir>` or `CHESS_APP_SRC` points to another ChessManager checkout
- `--no-app` skips ChessManager; `--with-app` re-enables it (default: on)
- the signed APK is also written to `build/ChessManager.apk`
- app version follows `VERSION`/`VERSION_CODE` unless `CHESS_APP_VERSION` and
  `CHESS_APP_VERSION_CODE` are set

## third: supported devices

### device support status

- `[ ]` planned support
- `[x]` device has build scripts and supports at least a minimal build

---

all 2.0 profiles target Android 8.0–8.1 (API 26–27). Install a LineageOS 15.1 or
other Android 8.x ROM; official and unofficial builds are accepted.

- [x] **Motorola Moto G4 Play** — `harpia` (min SDK 26, max SDK 27)
- [x] **Motorola Moto G4 / G4 Plus** — `athene` (min SDK 26, max SDK 27)
- [x] **Motorola Moto G3 (2015)** — `osprey` (min SDK 26, max SDK 27)
- [x] **Motorola Moto E LTE (2015)** — `surnia` (min SDK 26, max SDK 27)
- [x] **Motorola Moto E 3G (2015)** — `otus` (min SDK 26, max SDK 27)
- [x] **Motorola Moto G3 Turbo** — `merlin` (min SDK 26, max SDK 27)
- [x] **Motorola Moto X Play** — `lux` (min SDK 26, max SDK 27)
- [x] **Motorola Moto G5** — `cedric` (min SDK 26, max SDK 27)
- [x] **Motorola Moto G5 Plus** — `potter` (min SDK 26, max SDK 27)
- [x] **Motorola Moto G5S** — `montana` (min SDK 26, max SDK 27)
- [x] **Motorola Moto G5S Plus** — `sanders` (min SDK 26, max SDK 27)
- [x] **Motorola Moto G6 Plus** — `evert` (min SDK 26, max SDK 27; A/B device)

### version codenames

- `1.0` — Opening Move (O): legacy Android SDK 24–25
- `2.0` — Gambit (G): Android SDK 26–27

The builder enforces the SDK range for each version.
