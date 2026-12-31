# Checks a copy of the app's Library folder: every seal, and that no page is missing. Reads only.
#   python3 tools/check-notes.py "<copy>/Application Support/Library"
import sys,os,json,hashlib
L=sys.argv[1]; bad=n=0
def body(p):
    b=open(p,'rb').read(); return b[37:] if b[:5]==b'SEAL1' else None
for r,_,fs in os.walk(L):
    for f in fs:
        p=os.path.join(r,f); b=open(p,'rb').read()
        if b[:5]==b'SEAL1':
            n+=1
            if hashlib.sha256(b[37:]).digest()!=b[5:37]: bad+=1; print('BAD SEAL',os.path.relpath(p,L))
print('sealed files',n,'bad',bad)
lib=json.loads(body(L+'/library.json')); print('library keys',{k:(len(v) if hasattr(v,'__len__') else v) for k,v in lib.items()})
for d in os.listdir(L+'/Documents'):
    m=json.loads(body(f'{L}/Documents/{d}/manifest.json')); miss=[]
    for g in m['pages']:
        base=f"{L}/Documents/{d}/pages/{g['id']}/"
        if not os.path.exists(base+f"{g['revision']}.json"): miss.append(g)
        if g.get('ink') is not None and not os.path.exists(base+f"{g['ink']}.ink"): miss.append(g)
    print(d[:8],'pages',len(m['pages']),'files',len(m.get('files',[])),'revision',m['revision'],'missing',len(miss))
