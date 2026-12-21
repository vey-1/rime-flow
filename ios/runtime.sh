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
"${sim[@]}" -DFLOW_PROBE -I"$lua" -IPackages/RimeKit/Sources/C "$root/ios/bridge.c" "$root/ios/probe.c" "$simlib" \
  Frameworks/*/ios-*simulator/*.a -lc++ -lz -liconv -framework Foundation -framework Security -framework UIKit \
  -o "$scratch/probe"
device=$(xcrun simctl list devices available -j | python3 -c 'import json,sys;print(next(d["udid"] for group in json.load(sys.stdin)["devices"].values() for d in group if d["name"].startswith("iPhone")))')
xcrun simctl bootstatus "$device" -b
unzip -q "$resources/SharedSupport.zip" -d "$scratch/shared"
unzip -q "$resources/wanxiang-mini.zip" -d "$scratch/base"
run_probe() {
  xcrun simctl spawn "$device" "$scratch/${3:-probe}" "$scratch/shared" "$scratch/$1" "$2" > "$scratch/$2.log" 2>&1 || { tail -25 "$scratch/$2.log"; return 1; }
  tail -12 "$scratch/$2.log"
  grep -E 'STATE |CAND |COMMIT |RESULT |wanxiang\.(prism|table)\.bin|loading dictionary|failed to load' "$scratch/$2.log" | tail -35 || true
}
mkdir "$scratch/stock"
cd "$scratch/stock"
printf 'config_version: "99999"\nschema_list: [{schema: wanxiang}]\nmenu: {page_size: 5}\n' > default.yaml
cat > wanxiang.schema.yaml <<'SCHEMA'
schema: {schema_id: wanxiang, name: Test, version: "1"}
engine:
  processors: [speller, selector, express_editor]
  segmentors: [abc_segmentor, fallback_segmentor]
  translators: [script_translator]
translator: {dictionary: scratch, enable_user_dict: false}
speller: {alphabet: abcdefghijklmnopqrstuvwxyz}
SCHEMA
printf '%b' '---\nname: scratch\nversion: "1"\nsort: by_weight\nuse_preset_vocabulary: false\n...\n山\tshan\t100\n河\the\t100\n山河\tshan he\t500\n' > scratch.dict.yaml
cd "$scratch/host"
"${sim[@]}" -DSTOCK_HOST -IPackages/RimeKit/Sources/C "$root/ios/probe.c" \
  Frameworks/*/ios-*simulator/*.a -lc++ -lz -liconv -framework Foundation -framework Security -framework UIKit -o "$scratch/bare"
for test in bare table trace; do
  ditto "$scratch/stock" "$scratch/$test"
  schema="$scratch/$test/wanxiang.schema.yaml"
  if [ "$test" = table ]; then
    sed -i '' 's/script_translator/table_translator/' "$schema"
    printf '山河\tshanhe\t500\n' >> "$scratch/$test/scratch.dict.yaml"
  elif [ "$test" = trace ]; then
    mkdir -p "$scratch/trace/lua"
    cp "$root/ios/trace.lua" "$scratch/trace/lua/"
    sed -i '' 's/\[script_translator\]/["lua_translator@*trace", script_translator]/' "$schema"
  fi
  echo "DIAGNOSTIC $test"
  run_probe "$test" stock bare || true
  grep -E 'TRACE|error|load.*component|entry count|syllables|entries|dictionary.*loaded' "$scratch/stock.log" | tail -24 || true
done
run_probe stock stock
run_probe base deploy
ls -lh "$scratch/base/build"
grep -A4 '^  algebra:' "$scratch/base/build/wanxiang.schema.yaml" || true
grep -E '^[EF]|error|failed' "$scratch/deploy.log" | head -30 || true
grep -E 'mixed_|dictionary:|language:|algebra:' "$scratch/base/build/wanxiang.schema.yaml" | head -35 || true
test -s "$scratch/base/build/wanxiang.table.bin"
test -s "$scratch/base/build/wanxiang.prism.bin"
test -s "$scratch/base/build/wanxiang.schema.yaml" || { tail -45 "$scratch/deploy.log"; exit 1; }
for variant in native plain; do
  ditto "$scratch/base" "$scratch/$variant"
  python3 - "$scratch/$variant/build/wanxiang.schema.yaml" "$variant" <<'PY'
from pathlib import Path
import sys, re
p = Path(sys.argv[1])
s = p.read_text()
keys = {"filters": ["uniquifier"]}
if sys.argv[2] == "native":
    keys.update(processors=["speller", "selector", "express_editor"],
                segmentors=["abc_segmentor", "fallback_segmentor"], translators=["script_translator"])
for key, values in keys.items():
    s, n = re.subn(r"^  " + key + r":\n(?:    - .*\n)+",
                   "  " + key + ":\n" + "".join("    - " + v + "\n" for v in values), s, flags=re.M)
    assert n == 1, key
p.write_text(s)
PY
  echo "DIAGNOSTIC $variant"
  run_probe "$variant" "$variant"
done
for mode in off on; do
  ditto "$scratch/base" "$scratch/$mode"
  run_probe "$mode" "$mode"
  grep -E 'CAND |^E' "$scratch/$mode.log" | head -30 || true
  grep -E '^(COMMIT |RESULT |NO_COMMIT )' "$scratch/$mode.log" >> "$root/out/runtime.txt"
done
grep 'RESULT mode=off loaded=0 mixed=0 pure=1' "$root/out/runtime.txt"
grep -E 'RESULT mode=on loaded=[1-9][0-9]* mixed=1 pure=1' "$root/out/runtime.txt"
xcrun simctl shutdown "$device"
