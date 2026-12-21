"""Package only the checked public Wanxiang baseline and public Flow tables."""
import hashlib
import sys
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root))
from tools import bootstrap, install


def build(output):
    archive = Path(sys.argv[2])
    if bootstrap.digest(archive) != bootstrap.WANXIANG_SHA:
        raise ValueError("Unexpected Wanxiang source")
    with ZipFile(archive) as base, ZipFile(output, "w", ZIP_DEFLATED) as out:
        for name in base.namelist():
            if not name.startswith("custom/") and not name.endswith("/"):
                out.writestr(name, base.read(name))
        for name, path in install.plan(None).items():
            if name.endswith((".dll", ".so")):
                continue
            data = path.read_bytes()
            if name.endswith(".tsv"):
                expected = {"english.tsv": bootstrap.ENGLISH_SHA,
                            "pinyin.tsv": bootstrap.PINYIN_SHA}[path.name]
                if hashlib.sha256(data).hexdigest() != expected:
                    raise ValueError(name)
            if name == "lua/mixed_split.lua":
                marker = b"    if type(package.loadlib)"
                assert data.count(marker) == 1
                data = data[:data.index(marker)] + b"""    local loader = rawget(_G, 'rime_flow_loader')
    if type(loader) == 'function' then split = loader(root) or false end
    return split
end
""" + data[data.index(b"\n-- English words the user picked"):]
            out.writestr(name, data)
        # The optional LTS model is not bundled in this pilot.
        lines = {k: v for k, v in install.LINES.items() if not k.startswith("engine/filters/")}
        lines["grammar"] = "null"
        lines["engine/filters"] = ('["lua_filter@*mixed_hooks*D", "lua_filter@*mixed_hooks*R", '
                                   '"lua_filter@*mixed_hooks*E", "lua_filter@*mixed_hooks*F", uniquifier]')
        out.writestr(install.CUSTOM, install.add_block("", lines))
        out.writestr("FLOW-SOURCES.txt", "Wanxiang 18.4.0 by amzxyz and contributors, CC BY 4.0, "
                     "https://github.com/amzxyz/rime-wanxiang (Flow hooks added). "
                     "English data includes cspell software-terms, MIT. See tools/bootstrap.py.")


if __name__ == "__main__":
    build(sys.argv[1])
