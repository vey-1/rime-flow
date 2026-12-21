#!/usr/bin/env bash
# Sourced after make schema in the isolated host checkout.
cd "$root"
python3 -m venv "$scratch/venv"
py="$scratch/venv/bin/python"
"$py" -m pip install --only-binary=:all: pypinyin==0.55.0
"$py" -B tools/bootstrap.py
resources="$scratch/host/Resources/SharedSupport"
"$py" -B ios/schema.py "$resources/wanxiang-mini.zip" .work/rime-wanxiang-base-18.4.0.zip
curl -fsSL --retry 3 https://www.lua.org/ftp/lua-5.4.8.tar.gz -o "$scratch/lua.tgz"
echo "4f18ddae154e793e46eeab727c59ef1c0c0c2b744e7b94219710d76f530629ae  $scratch/lua.tgz" | shasum -a 256 -c -
tar -xzf "$scratch/lua.tgz" -C "$scratch"
lua="$scratch/lua-5.4.8/src"
arch=$(uname -m)
case "$arch" in
  arm64) target=aarch64-apple-ios-sim ;;
  x86_64) target=x86_64-apple-ios ;;
  *) exit 2 ;;
esac
rustup target add "$target"
cargo rustc --locked --release --lib --target "$target" --crate-type staticlib
simlib="$root/target/$target/release/librime_mixed_input.a"
cd "$scratch/host"
xcrun -sdk iphoneos clang -target arm64-apple-ios15.0 -I"$lua" -c "$root/ios/bridge.c" -o "$scratch/bridge.o"
sim=(xcrun -sdk iphonesimulator clang -target "$arch-apple-ios15.0-simulator")
"${sim[@]}" -DFLOW_PROBE -I"$lua" -c "$root/ios/bridge.c" -o "$scratch/probe.o"
device=$(xcrun simctl list devices available -j | python3 -c 'import json,sys;print(next(d["udid"] for k,g in json.load(sys.stdin)["devices"].items() if ".iOS-" in k for d in g if d["name"].startswith("iPhone")))')
cp "$root/ios/FlowTests.swift" Packages/RimeKit/Tests/RimeKitTests/
(
  cd Packages/RimeKit
  xcodebuild test -scheme RimeKit -destination "platform=iOS Simulator,id=$device" \
    -parallel-testing-enabled NO -only-testing:RimeKitTests/FlowTests/testFlow \
    -derivedDataPath "$scratch/test-build" "OTHER_LDFLAGS=\$(inherited) $scratch/probe.o $simlib" \
    > "$scratch/flow.log" 2>&1 || {
    grep -E 'FLOW enabled|error:|failed|skipped' "$scratch/flow.log" | tail -30 || true
    tail -12 "$scratch/flow.log"
    exit 1
  }
)
grep -E 'FLOW enabled|testFlow.*passed' "$scratch/flow.log" | tee "$root/out/runtime.txt"
grep -E 'testFlow.*passed' "$root/out/runtime.txt"
test "$(grep -c 'FLOW enabled=' "$root/out/runtime.txt")" = 4
unzip -q "$resources/SharedSupport.zip" -d "$scratch/shared"
unzip -q "$resources/wanxiang-mini.zip" -d "$scratch/base"
ditto FlowBuild "$scratch/base/build"
