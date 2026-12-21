#!/usr/bin/env bash
# Run from WSL or Linux. Accept a cached, pinned Hamster tarball as $1.
set -euo pipefail
export PATH="$HOME/.cargo/bin:$PATH"
cd "$(dirname "$0")/../.."
root="$PWD"
rev=$(git rev-parse HEAD)
git diff --quiet HEAD -- || { echo 'Commit tracked changes before packaging.' >&2; exit 1; }
cache="${XDG_CACHE_HOME:-$HOME/.cache}/rime-flow-ios"
export CARGO_TARGET_DIR="$cache/target"
export IPHONEOS_DEPLOYMENT_TARGET=15.0
mkdir -p "$cache" "$root/target/ios-local"
work=$(mktemp -d "$cache/build.XXXXXXXX")
host=6fdc80b2bec64dd2f15d29f60e44c78f2b27b571
archive="${1:-$cache/$host.tar.gz}"
if [ ! -f "$archive" ] && [ "$#" -eq 0 ]; then
  curl -fsSL --retry 3 "https://codeload.github.com/imfuxiao/Hamster/tar.gz/$host" -o "$work/download"
  archive="$work/download"
fi
echo "b247d33a9944d57ecfb379c7bf7816371d7c1d8edb6500f5ac4eedc1b3cfd008  $archive" | sha256sum -c -
if [ "$archive" = "$work/download" ]; then cp "$archive" "$cache/$host.tar.gz"; fi
tar -xOf "$archive" "Hamster-$host/Frameworks/librime.xcframework/ios-arm64/librime.a" > "$work/librime.a"
grep -aqF 'Lua 5.4.8' "$work/librime.a"
bin="$(rustc --print sysroot)/lib/rustlib/$(rustc -vV | sed -n 's/^host: //p')/bin"
cargo fmt --check
cargo clippy --locked --all-targets -- -D warnings
cargo test --locked
cargo rustc --locked --release --lib --target aarch64-apple-ios --crate-type staticlib
cp "$CARGO_TARGET_DIR/aarch64-apple-ios/release/librime_mixed_input.a" "$work/"
cd "$work"
"$bin/llvm-nm" --defined-only --extern-only librime.a > host.txt
"$bin/llvm-nm" --extern-only librime_mixed_input.a > rust.txt
grep -E ' T _luaopen_rime_mixed_split$' rust.txt
awk '/ U _lua(L)?_/ {print $NF}' rust.txt | LC_ALL=C sort -u > required.txt
test -s required.txt
while read -r symbol; do
  grep -Fq " T $symbol" host.txt || { echo "Missing $symbol"; exit 1; }
done < required.txt
member=$(ar t librime_mixed_input.a | sed -n '/^rime_mixed_input.*\.o$/p' | sed -n '1p')
ar p librime_mixed_input.a "$member" > sample.o
"$bin/llvm-readobj" --macho-version-min sample.o > object.txt
grep -F 'Arch: aarch64' object.txt
grep -E 'LC_VERSION_MIN_IPHONEOS|Platform: ios$|Platform: iOS$' object.txt
{
  echo "Rime Flow $rev"
  echo "Hamster $host / Lua 5.4.8"
  echo 'iPhone ARM64 Rust archive only. No Xcode link, signature or device test.'
  rustc -V
  cat object.txt required.txt
} > manifest.txt
sha256sum librime_mixed_input.a manifest.txt > SHA256SUMS
zip -q core.zip librime_mixed_input.a manifest.txt SHA256SUMS
unzip -tq core.zip
dest="$root/target/ios-local/core-$rev.zip"
cp core.zip "$dest"
sha256sum "$dest"
