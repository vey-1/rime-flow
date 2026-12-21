"""Build the pure Lua pilot from verified public files; no native code in ZIP."""
from pathlib import Path
import math, re, struct, sys
from zipfile import ZipFile, ZIP_DEFLATED
here = Path(__file__).resolve().parent
root = here.parents[1]
sys.path.insert(0, str(root))
from tools import bootstrap, install


def rows(name, sha):
    path = root / 'private' / name
    if bootstrap.digest(path) != sha:
        raise ValueError(name)
    return [(s, int(n)) for s,n in (line.split('\t') for line in path.read_text('utf8').splitlines())]


def index():
    src = (root/'src/segment.rs').read_text('utf8')
    syl = set(src.split('const SYLLABLES: &str = "')[1].split('";')[0].replace('\\','').split())
    zh = rows('pinyin.tsv', bootstrap.PINYIN_SHA)
    en = rows('english.tsv', bootstrap.ENGLISH_SHA)
    zsum, esum = sum(n for _,n in zh), sum(n for _,n in en)
    cost = {}
    for key,n in zh:
        parts = key.split("'")
        if len(parts)<=4 and all(x in syl for x in parts):
            k = ''.join(parts)
            cost[k] = min(cost.get(k,100), math.log(zsum/(n+1)))
    for c in 'abcdefghijklmnopqrstuvwxyz':
        if c in 'iuv' or c not in syl:
            cost[c] = min(cost.get(c,100),10 if c in 'iuv' else 6)
    for c in ('zh','ch','sh'):
        cost[c] = min(cost.get(c,100),6)
    counts, best = {}, {}
    for word,n in en:
        k=word.lower()
        if not re.fullmatch('[a-z]{1,24}', k): continue
        counts[k]=counts.get(k,0)+n
        top=best.get(k,('',-1))
        if n>top[1] or (n==top[1] and word==k): best[k]=(word,n)
    words={}
    def price(k,typed):
        word=best[k][0]
        return math.log(esum/(counts[k]+1)) + 4*(typed<=2 and not word.isupper()) + 2*(k in syl)
    for k in counts:
        if len(k)>1 or k=='i': words[k]=(price(k,len(k)),best[k][0])
    # Limit the mobile index to single omissions and adjacent transpositions.
    for k in sorted(counts,key=counts.get,reverse=True)[:10000]:
        if len(k)<4 or math.log(esum/(counts[k]+1))>=14.5: continue
        for i in range(len(k)):
            for s in (k[:i]+k[i+1:], k[:i]+k[i:i+2][::-1]+k[i+2:]):
                if len(s)<4 or s in counts: continue
                val=(price(k,len(s))+12,best[k][0])
                if s not in words or val < words[s]: words[s]=val
    buckets=[bytearray() for _ in range(65536)]
    for k in sorted(set(cost)|set(words)):
        h=0
        for c in k.encode(): h=(h*131+c)&65535
        z=round(cost[k]*1000) if k in cost else 0
        e,w=words.get(k,(0,''))
        buckets[h].extend(f'\n{k}:{z}:{round(e*1000)}:{w}'.encode())
    offsets=bytearray()
    body=bytearray()
    for b in buckets:
        offsets.extend(struct.pack('<I',len(body)))
        body.extend(b)
    offsets.extend(struct.pack('<I',len(body)))
    return bytes(offsets+body)


def build(base,output):
    if bootstrap.digest(base)!=bootstrap.WANXIANG_SHA: raise ValueError('base')
    with ZipFile(base) as src, ZipFile(output,'w',ZIP_DEFLATED) as out:
        for name in src.namelist():
            if not name.startswith('custom/') and not name.endswith('/'):
                out.writestr(name,src.read(name))
        for name,path in install.plan(None).items():
            if name.startswith('mixed-input/'): continue
            data=path.read_bytes()
            if name=='lua/mixed_split.lua':
                a=data.index(b'    if type(package.loadlib)')
                b=data.index(b'\n-- English words the user picked')
                data=data[:a]+b"""    local ok, factory = pcall(require, 'flow_pure')
    if ok then
        local ready, fn = pcall(factory, root)
        if ready then split = fn or false end
    end
    return split
end
"""+data[b:]
            out.writestr(name,data)
        out.writestr('mixed-input/flow.idx',index())
        out.write(here/'flow_pure.lua','lua/flow_pure.lua')
        out.writestr(install.CUSTOM,install.add_block('',{**install.LINES,'grammar':'null'}))
        out.writestr('FLOW-SOURCES.txt','Based on Wanxiang 18.4.0 by amzxyz and contributors, CC BY 4.0 https://github.com/amzxyz/rime-wanxiang ; added Rime Flow hooks and Lua index. English sources include cspell software-terms (MIT) https://github.com/streetsidesoftware/cspell-dicts . See tools/bootstrap.py and LICENSE in vey-1/rime-flow.')
if __name__=='__main__':
    build(Path(sys.argv[1]),Path(sys.argv[2]))
