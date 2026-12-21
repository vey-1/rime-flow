from pathlib import Path
import sys,re,zipfile
sys.path.insert(0,'eval')
from build_sets import keys_for
p=Path('target/pure')
rows=[]
for line in Path('eval/cases/tech.tsv').read_text('utf8').splitlines():
    if not line or line.startswith('#'): continue
    target,keys,kind=line.split('\t')
    rows.append(('typo' if keys else kind,keys or keys_for(target),' '.join(re.findall('[A-Za-z]+',target)).lower()))
for line in Path('examples/inputs.tsv').read_text('utf8').splitlines():
    if line and not line.startswith('#'):
        rows.append(('example',*line.split('\t')))
if sys.argv[1]=='prepare':
    with zipfile.ZipFile(p/'flow.zip') as z:
        assert z.testzip() is None
        assert not any(n.endswith(('.so','.dll','.dylib','.a','.exe')) for n in z.namelist())
        z.extractall(p)
    (p/'inputs').write_bytes(''.join(s+'\n' for _,s,_ in rows).encode())
    print('rows',len(rows),'index', (p/'mixed-input/flow.idx').stat().st_size)
else:
    for impl in ['rust','pure']:
        log=(p/(impl+'.log')).read_text('utf8').splitlines()
        print(impl,log[0],log[-1])
        assert len(log)==len(rows)+2
        stats={}
        for (group,s,want),record in zip(rows,log[1:-1]):
            key,raw=record.split('\t',1)
            assert key==s
            fields=raw.split('\t')
            pieces=[]
            for t in fields[2:]:
                if t.startswith('P:'):
                    _,a,b=t.split(':')
                    pieces.append('['+s[int(a):int(b)]+']')
                else: pieces.append(t[2:])
            got=' '.join(pieces) if group=='example' else ' '.join(x for x in pieces if not x.startswith('[')).lower()
            if group=='example':print(s,got,got==want)
            stat=stats.setdefault(group,[0,0,0])
            stat[0]+=1
            stat[1]+=int(got==want)
            stat[2]+=int(bool(raw) and float(fields[0]) < -1)
        print(stats)
