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

### supported build hosts

- x86_64 Linux
- ARM64 Android (Termux)

### theme overlays

the builder creates RRO overlays for `com.android.systemui` and bundles them into
`/system/overlay` (the recovery installer only copies them; the APKs are built on
the host during `./build.sh`).

- disabled by default; use `--build-overlays` (alias `--theme`) to compile and
  bundle them on the host; `--no-theme` keeps them out
- dependencies: `aapt2`, `apksigner`, `keytool`, plus `android.jar`
- `android.jar` (API 24/25) is downloaded from Google on the first theme build
  and cached in `temp/framework/`; set `CHESS_ANDROID_JAR` to use a local copy
- the signing key is generated automatically at `temp/keystore/chessdr0id.jks`
- override with `CHESS_KEYSTORE`, `CHESS_KEYSTORE_PASS`, and `CHESS_KEY_ALIAS`
- styles live in `overlays/systemui/res/values/theme.xml` (clock size/padding,
  battery and status bar icon sizes); add new overlay directories with an
  `AndroidManifest.xml` plus `res/` to bundle more

on Android 7.1 the clock position (left/center/right) and seconds are runtime
settings, not overlay resources; overlays can change the clock size/color/padding
and the status bar icon dimensions.

## third: supported devices

### device support status

- `[ ]` planned support
- `[x]` device has build scripts and supports at least a minimal build

---

- [x] **Motorola Moto G4 Play** — `harpia`
  - Minimum SDK: 24
  - Maximum SDK: 25
- [x] **Motorola Moto G4 / G4 Plus** — `athene`
  - Minimum SDK: 24
  - Maximum SDK: 25
- [x] **Motorola Moto G3 (2015)** — `osprey`
  - Minimum SDK: 24
  - Maximum SDK: 25
- [x] **Motorola Moto E (2015)** — `surnia`
  - Minimum SDK: 24
  - Maximum SDK: 25
- [x] **Motorola Moto E 3G (2015)** — `otus`
  - Minimum SDK: 24
  - Maximum SDK: 25
  - 1.0 (Opening Move) only for now; 2.0 support is uncertain (LineageOS 14.1 / MSM8610 platform).
- [x] **Motorola Moto G3 Turbo** — `merlin`
  - Minimum SDK: 24
  - Maximum SDK: 25
  - Use a 1.0-compatible ROM (LineageOS 14.1); LineageOS 17.1 is API 29 and outside the supported range.
- [x] **Motorola Moto X Play** — `lux`
  - Minimum SDK: 24
  - Maximum SDK: 25
  - Use a 1.0-compatible ROM (LineageOS 14.1); LineageOS 17.1 is API 29 and outside the supported range.

### version codenames

- `1.0` — Opening Move (O): Android SDK 24–25
- `2.0` — requires Android SDK 26–27

The builder enforces the SDK range for each version.
