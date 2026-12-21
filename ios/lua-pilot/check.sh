#!/usr/bin/env bash
set -euo pipefail
root="$PWD"
out="$PWD/out"
mkdir -p "$out"
cd "$(mktemp -d)"
rev=6fdc80b2bec64dd2f15d29f60e44c78f2b27b571
curl -fsSL --retry 3 "https://codeload.github.com/imfuxiao/Hamster/tar.gz/$rev" -o host.tgz
echo 'b247d33a9944d57ecfb379c7bf7816371d7c1d8edb6500f5ac4eedc1b3cfd008  host.tgz' | shasum -a 256 -c -
tar -xzf host.tgz --strip-components=1
make schema > "$out/schema.log" 2>&1 || { tail -30 "$out/schema.log"; exit 1; }
test -s Resources/SharedSupport/SharedSupport.zip
test -s Resources/SharedSupport/wanxiang-mini.zip
shasum -a 256 Resources/SharedSupport/*.zip
python3 -m venv venv
venv/bin/python -m pip install --only-binary=:all: pypinyin==0.55.0
venv/bin/python -B "$root/tools/bootstrap.py"
venv/bin/python -B "$root/ios/lua-pilot/pack.py" "$root/.work/rime-wanxiang-base-18.4.0.zip" "$out/Flow-Lua-Pilot.zip"
cp "$out/Flow-Lua-Pilot.zip" Resources/SharedSupport/
cp "$root/ios/lua-pilot/LuaOnlyTests.swift" Packages/RimeKit/Tests/RimeKitTests/
device=$(xcrun simctl list devices available -j | python3 -c 'import json,sys;print(next(d["udid"] for k,g in json.load(sys.stdin)["devices"].items() if ".iOS-" in k for d in g if d["name"].startswith("iPhone")))')
cd Packages/RimeKit
xcodebuild -version
xcodebuild -list | tail -25
testcase=RimeKitTests/LuaOnlyTests/testLuaOnly
xcodebuild test -scheme RimeKit -destination "platform=iOS Simulator,id=$device" \
  -parallel-testing-enabled NO -only-testing:"$testcase" \
  -derivedDataPath "$PWD/.derived" > "$out/stock.log" 2>&1 || {
  grep -E 'FLOW enabled|error:|failed|skipped' "$out/stock.log" | tail -30 || true
  tail -15 "$out/stock.log"
  exit 1
}
grep -E 'FLOW enabled|Executed |testLuaOnly.*passed' "$out/stock.log"
grep -E 'testLuaOnly.*passed' "$out/stock.log"
grep "FLOW enabled" "$out/stock.log" > "$out/result.txt"
shasum -a 256 "$out/Flow-Lua-Pilot.zip" >> "$out/result.txt"
