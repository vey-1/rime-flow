#!/usr/bin/env bash
# Isolated runtime pilot, with public data only and no signing.
set -euo pipefail
root="$PWD"
scratch=$(mktemp -d)
rev=6fdc80b2bec64dd2f15d29f60e44c78f2b27b571
mkdir -p "$root/out/Payload" "$scratch/host"
xcodebuild -version
rustup target add aarch64-apple-ios
export IPHONEOS_DEPLOYMENT_TARGET=15.0
cargo rustc --locked --release --lib --target aarch64-apple-ios --crate-type staticlib
lib="$root/target/aarch64-apple-ios/release/librime_mixed_input.a"
curl -fsSL --retry 3 "https://codeload.github.com/imfuxiao/Hamster/tar.gz/$rev" -o "$scratch/host.tgz"
cd "$scratch"
echo 'b247d33a9944d57ecfb379c7bf7816371d7c1d8edb6500f5ac4eedc1b3cfd008  host.tgz' | shasum -a 256 -c -
tar -xzf host.tgz --strip-components=1 -C host
cd host
strings Frameworks/librime.xcframework/ios-arm64/librime.a > ../strings.txt
grep -F 'Lua 5.4.8' ../strings.txt | head -c 200
make schema > ../schema.log 2>&1 || { tail -40 ../schema.log; exit 1; }
source "$root/ios/runtime.sh"
python3 - "$lib" "$scratch/bridge.o" <<'PY'
from pathlib import Path
import re, sys
p = Path('Hamster.xcodeproj/project.pbxproj')
s = p.read_text()
def change(m):
    block = m[0]
    if 'PRODUCT_BUNDLE_IDENTIFIER = dev.fuxiao.app.Hamster' in block:
        return block.replace('OTHER_LDFLAGS = "";', 'OTHER_LDFLAGS = ("$(inherited)", "' + sys.argv[2] + '", "' + sys.argv[1] + '");')
    return block
s = re.sub(r'isa = XCBuildConfiguration;[^}]*?\n\s*};', change, s)
assert s.count(sys.argv[2]) == 4
p.write_text(s)
PY
python3 "$root/ios/standalone.py"
xcodebuild -quiet -project Hamster.xcodeproj -scheme Hamster -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$scratch/build" \
  CODE_SIGNING_ALLOWED=NO COPY_PHASE_STRIP=NO STRIP_INSTALLED_PRODUCT=NO build \
  > ../xcode.log 2>&1 || { grep -E 'error:|fatal:' ../xcode.log | tail -35; tail -20 ../xcode.log; exit 1; }
app="$scratch/build/Build/Products/Release-iphoneos/Hamster.app"
ext="$app/PlugIns/HamsterKeyboard.appex"
ditto "$scratch/shared" "$ext/FlowSupport"
ditto "$scratch/base" "$ext/FlowSeed"
test -s "$ext/FlowSeed/build/wanxiang.schema.yaml"
test -s "$ext/FlowSupport/hamster.yaml"
test -s "$ext/FlowSeed/mixed-input/pinyin.tsv"
test -s "$ext/FlowSeed/lua/mixed_split.lua"
binary="$ext/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$ext/Info.plist")"
file "$binary" | tee "$root/out/link.txt"
nm "$binary" > ../symbols.txt
grep -E ' [Tt] _luaopen_rime_mixed_split$' ../symbols.txt | tee -a "$root/out/link.txt"
ditto "$app" "$root/out/Payload/Hamster.app"
cd "$root/out"
ditto -c -k --keepParent Payload ios-unsigned-runtime.ipa
unzip -tq ios-unsigned-runtime.ipa
shasum -a 256 ios-unsigned-runtime.ipa | tee -a link.txt
