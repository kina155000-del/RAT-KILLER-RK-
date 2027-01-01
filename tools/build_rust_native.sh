#!/usr/bin/env bash
# Build the Rust extension before importing/exporting the Godot project.
# All compiled binaries are generated, never checked into the branch.
set -euo pipefail
mode="${1:-linux}"
toolchain="1.101.0"
manifest="rust/Cargo.toml"
if ! command -v rustup >/dev/null 2>&1; then
  tempdir="$(mktemp -d)"
  tmp="$tempdir/rustup-init"
  curl --fail --location --retry 3 https://static.rust-lang.org/rustup/dist/x86_64-unknown-linux-gnu/rustup-init -o "$tmp"
  chmod +x "$tmp"
  "$tmp" -y --no-modify-path --profile minimal --default-toolchain "$toolchain"
  rm -rf "$tempdir"
  export PATH="$HOME/.cargo/bin:$PATH"
fi
rustup toolchain install "$toolchain" --profile minimal
rustup run "$toolchain" rustc --version
export PATH="$HOME/.cargo/bin:$PATH"
mkdir -p native
rustup run "$toolchain" cargo build --locked --release --manifest-path "$manifest"
cp rust/target/release/librk_native.so native/librk_native.so
test -s native/librk_native.so
if [[ "$mode" == verify ]]; then
  rustup run "$toolchain" cargo test --locked --release --manifest-path "$manifest"
elif [[ "$mode" == win ]]; then
  rustup target add --toolchain "$toolchain" x86_64-pc-windows-gnu
  export CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER=x86_64-w64-mingw32-gcc
  rustup run "$toolchain" cargo build --locked --release --target x86_64-pc-windows-gnu --manifest-path "$manifest"
  cp rust/target/x86_64-pc-windows-gnu/release/rk_native.dll native/rk_native.dll
  test -s native/rk_native.dll
elif [[ "$mode" == android ]]; then
  ndk="${2:?Android NDK directory required}"
  bin="$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin"
  test -d "$bin"
  rustup target add --toolchain "$toolchain" aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
  export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$bin/aarch64-linux-android23-clang"
  export CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_LINKER="$bin/armv7a-linux-androideabi23-clang"
  export CARGO_TARGET_X86_64_LINUX_ANDROID_LINKER="$bin/x86_64-linux-android23-clang"
  for pair in "aarch64-linux-android:arm64-v8a" "armv7-linux-androideabi:armeabi-v7a" "x86_64-linux-android:x86_64"; do
    target="${pair%%:*}"; abi="${pair##*:}"
    rustup run "$toolchain" cargo build --locked --release --target "$target" --manifest-path "$manifest"
    mkdir -p "native/android/$abi"
    cp "rust/target/$target/release/librk_native.so" "native/android/$abi/librk_native.so"
    test -s "native/android/$abi/librk_native.so"
  done
fi
