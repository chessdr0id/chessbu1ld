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
  - Maximum SDK: 27
- [x] **Motorola Moto G84 5G** — `bangkk`
