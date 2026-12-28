"""python -X utf8 build.py -> index.html (self-contained design doc). Also checks the matrix."""
from html import escape as E
import data as X, draw
apps=[("Goodnotes",2),("Notability",4),("OpenLeaf",6)]
assert sum(g[1] for g in X.GROUPS.values())==100==sum(c[1] for c in X.C)
def tot(i,w=None):
    w=w or {k:g[1] for k,g in X.GROUPS.items()}; n=sum(w.values()); r=0
    for k in w: a=[x[i] for x in X.A if x[-1]==k and x[i] is not None]; r+=w[k]/n*sum(a)/len(a)*20
    return r
def dt(sc,w=None): w=w or [c[1] for c in X.C]; return sum(a*b for a,b in zip(sc,w))/sum(w)*20
base=[tot(i) for _,i in apps]; flips=[]
for k in X.GROUPS:
    for m in(.75,1.25):
        w={j:g[1]*(m if j==k else 1) for j,g in X.GROUPS.items()}
        if tot(4,w)>tot(2,w): flips.append((X.GROUPS[k][0],"less" if m<1 else "more"))
ids={d[0] for d in X.D}; dflip=[]
for d in X.D:
    s=[dt(o[1]) for o in d[2]]; assert s.index(max(s))==d[3],d[0]; assert set(d[6])<=ids
    for i in range(len(X.C)):
        for m in(.75,1.25):
            w=[c[1]*(m if j==i else 1) for j,c in enumerate(X.C)]; t=[dt(o[1],w) for o in d[2]]
            if t.index(max(t))!=d[3]: dflip.append(d[1])
print("apps",[round(b,1) for b in base],"flips",flips,"decision flips",set(dflip))
def shot(f):
    s=f(); lg="".join(f"<li><b>{E(a)}.</b> {E(b)}</li>" for a,b in s.p)
    return f'<figure><figcaption>{E(s.t)}</figcaption><div class="scr">{s.svg()}</div><ol class="lg">{lg}</ol></figure>'
def sc(n): return f'<span class="s s{n}">{n}</span>' if n is not None else '<span class="s s0">?</span>'
def av(k,i): a=[x[i] for x in X.A if x[-1]==k and x[i] is not None]; return sum(a)/len(a)
rows="".join(f'<tr class="g"><th colspan="5">{g[0]} <small>weight {g[1]}. {g[2]}.</small></th></tr>'+"".join(f'<tr><th>{E(a[0])}</th>'+"".join(f'<td>{sc(a[i])}{E(a[i-1])}</td>' for i in(2,4,6))+f'<td class="us">{sc(a[9])}{E(a[7])} <small>{a[8]} · {a[10]}</small></td></tr>' for a in X.A if a[-1]==k) for k,g in X.GROUPS.items())
bars="".join(f'<div class="b{" us" if n=="Ours (target)" else ""}"><span>{n}</span><i style="width:{v*.62:.1f}%"></i><b>{v:.0f}</b></div>' for n,v in [(n,tot(i)) for n,i in apps]+[("Ours (target)",tot(9))])
grp="".join(f'<tr><th>{g[0]}</th><td>{g[1]}</td>'+"".join(f'<td>{av(k,i):.1f}</td>' for i in(2,4,6,9))+'</tr>' for k,g in X.GROUPS.items())
def dec(d):
    r="".join(f'<tr class="{"win" if i==d[3] else ""}"><th>{E(n)}</th>'+"".join(f"<td>{x}</td>" for x in s)+f"<td><b>{dt(s):.0f}</b></td></tr>" for i,(n,s) in enumerate(d[2]))
    return f'<section class="dec" id="d-{d[0]}"><h3>{E(d[1])}: {E(d[2][d[3]][0])}</h3><p>{E(d[4])}</p><div class="tw"><table class="num"><tr><th>Option</th>{"".join(f"<th>{c[0]}<small> {c[1]}</small></th>" for c in X.C)}<th>Total</th></tr>{r}</table></div><p class="chg"><b>Would change this:</b> {E(d[5])}</p></section>'
def dmap():
    pos=dict(ink=(20,40),format=(20,270),bar=(20,440),start=(300,20),shell=(300,100),math=(300,180),index=(300,260),check=(300,340),new=(300,440),calc=(20,150),sync=(580,260),ai=(860,260)); o=[]
    D={d[0]:d for d in X.D}
    for d in X.D:
        for q in d[6]:
            a,b=pos[q],pos[d[0]]; o.append(f'<path class="e" d="M{a[0]+230} {a[1]+30}C{a[0]+262} {a[1]+30} {b[0]-32} {b[1]+30} {b[0]-5} {b[1]+30}" marker-end="url(#ar)"/>')
    for k,(x,y) in pos.items():
        d=D[k]; o.append(f'<a href="#d-{k}"><rect class="nd" x="{x}" y="{y}" width="230" height="60" rx="10"/><text class="k" x="{x+14}" y="{y+24}">{E(d[1])}</text><text class="v" x="{x+14}" y="{y+45}">{E(MAP[k])}</text></a>')
    return f'<div class="tw"><svg class="map" viewBox="0 0 1110 520" role="img" aria-label="Decision map"><defs><marker id="ar" viewBox="0 0 8 8" refX="7" refY="4" markerWidth="7" markerHeight="7" orient="auto"><path d="M0 0L8 4L0 8z" class="ah"/></marker></defs>{"".join(o)}</svg></div>'
MAP=dict(ink="Apple PencilKit",format="Folder of small files",bar="Goodnotes bar + Compact",start="Parts of OpenLeaf",shell="SwiftUI + UIKit editor",math="MyScript, tested first",index="Rebuildable index",check="Unit tests + review",new="Tap: note. Arrow: menu",calc="Our calculator",sync="Folder first, then iCloud",ai="On the device")
BET=[("Math happens on the page","Goodnotes converts and graphs. Ours adds variables, units and answers that update as you change a number."),("Goodnotes' layout, with a way out","Same bars and order. Compact mode removes about 88 points of fixed bars."),("Mistakes can be undone later","Version history plus single-page trash. I found neither app offering both."),("Locks that protect","Real encryption with a recovery key. Goodnotes' lock does not encrypt."),("Search reaches everything","Handwriting, PDFs and recordings, opening at the exact spot."),("Backups you can trust","To any folder, with older copies kept and checked, locked notes included.")]
WOR=[("Editing handwriting","Goodnotes' reflow, spellcheck and restyle took a full team. Ours come late, or never."),("Other devices","iPad first. Notability already runs on Android and the web."),("Live sharing","Not planned, since the app is only for you."),("Templates and stickers","No store."),("AI breadth","Fewer tools, and on-device AI is likely weaker than their cloud AI."),("Polish","Theirs has years of fixes behind it.")]
li=lambda L:"".join(f"<li><b>{a}.</b> {b}</li>" for a,b in L)
flow='<ol class="flow">'+"".join(f"<li><b>{a}</b><span>{b}</span></li>" for a,b in [("1. This design doc","You approve the layout and choices."),("2. Mini app","Clickable, in a browser, compared with the three apps."),("3. Code spec","<a href=\"code-spec.md\">Written</a>. Architecture, data, speed targets and tests."),("4. Swift app","Unit tested and reviewed here, then pushed to a private GitHub repository."),("5. Your MacBook","You open it in Xcode and test with the Pencil.")])+'</ol>'
RE=[("Drawing page","Adapt","Careful work: nearby pages load early, and sharp tiles load only when zoomed. We add continuous scrolling and more zoom."),("Papers and covers","Adapt","Drawn by code, so they stay sharp. We draw our own covers."),("Tape and sticky notes","Adapt","Good base. Undo needs to cover more."),("ZIP import","Reuse with small edits","Well tested."),("Whole-page merging","Adapt","Keeps both versions after a conflict. It still needs rules for PDFs, page order and deletions."),("PDF","Adapt","Display is good. Each PDF must become its own file, or pages can show the wrong PDF."),("Backup","Adapt","A read error can delete good copies, and it keeps only one version."),("Ink saving","Rewrite","It waits for a 0.4 second pause, with no maximum wait."),("Library storage","Rewrite","One file holds everything and is rewritten after each change."),("Locks","Rewrite","They hide notes but do not encrypt them."),("Math, audio, shapes, text boxes, tabs, study","Build new","OpenLeaf has none of these.")]
re="".join(f"<tr><th>{a}</th><td>{b}</td><td>{c}</td></tr>" for a,b,c in RE)
css=""":root{--bg:#fff;--fg:#26231f;--mut:#5f5a52;--ln:#ddd6ca;--soft:#f7f3ec;--us:#f9e6dd;--ac:#a63f25;--pl:#553c63}
@media(prefers-color-scheme:dark){:root{--bg:#1b1a18;--fg:#f2ede4;--mut:#b5aea3;--ln:#3d3933;--soft:#262420;--us:#3a2a24;--ac:#f0906f;--pl:#c9aed8}}
*{box-sizing:border-box}html{scroll-padding-top:60px}body{margin:0;background:var(--bg);color:var(--fg);font:17px/1.55 system-ui,sans-serif}main{max-width:1180px;margin:auto;padding:0 24px 80px}h1,h2{font-family:Georgia,serif;line-height:1.15;text-wrap:balance}h1{font-size:42px;margin:48px 0 12px}h2{font-size:30px;margin:72px 0 12px}h3{font-size:20px;margin:0 0 6px}p{max-width:70ch}
nav{position:sticky;top:0;background:var(--bg);border-bottom:1px solid var(--ln);z-index:2}nav div{max-width:1180px;margin:auto;padding:10px 24px;display:flex;gap:22px;overflow-x:auto;white-space:nowrap}a{color:var(--ac)}nav a{text-decoration:none;font-size:15px}
figure{margin:32px 0 48px}figcaption{font-weight:600;font-size:20px;margin-bottom:10px}.scr{overflow-x:auto}.scr svg{display:block;width:100%;min-width:820px;border:1px solid var(--ln);border-radius:14px}.lg{columns:2;column-gap:36px;padding-left:26px;margin:16px 0 0;font-size:16px}.lg li{break-inside:avoid;margin-bottom:7px}.lg li::marker{color:#d6336c;font-weight:700}
.tw{overflow-x:auto}table{border-collapse:collapse;width:100%;font-size:15px}th,td{text-align:left;vertical-align:top;padding:9px 10px;border-bottom:1px solid var(--ln)}.mx{min-width:980px}.mx td{width:20%}.mx td.us{width:28%}.us{background:var(--us)}small{color:var(--mut);font-weight:400}.g th{background:var(--soft);font-size:16px;padding-top:12px}.s{float:left;width:23px;height:23px;line-height:23px;border-radius:6px;text-align:center;font-weight:700;font-size:13px;margin:0 8px 2px 0;color:#26231f}.s0{background:#e4e0d8}.s1{background:#f3c9bd}.s2{background:#f6dcb8}.s3{background:#efe8b8}.s4{background:#cfe5c4}.s5{background:#9fd3a8}
.num{min-width:760px;font-variant-numeric:tabular-nums}.win{background:var(--us)}.dec{margin:30px 0 38px}.chg{font-size:15px;color:var(--mut)}.b{display:flex;align-items:center;gap:12px;margin:8px 0}.b span{width:130px}.b i{height:26px;background:var(--mut);opacity:.55;border-radius:4px}.b.us{background:none}.b.us i{background:var(--ac);opacity:1}
.two{display:grid;grid-template-columns:1fr 1fr;gap:40px}.two ul{padding-left:20px}.two li{margin-bottom:9px}.flow{list-style:none;padding:0;display:grid;grid-template-columns:repeat(5,1fr);gap:18px}.flow li{border-top:3px solid var(--pl);padding-top:10px}.flow span{display:block;color:var(--mut);font-size:15px}
.map{min-width:900px;width:100%;font-family:system-ui}.map a{text-decoration:none}.nd{fill:var(--soft);stroke:var(--pl)}.k{font-size:13px;fill:var(--mut)}.v{font-size:15px;font-weight:600;fill:var(--fg)}.e{fill:none;stroke:var(--mut);stroke-width:1.6}.ah{fill:var(--mut)}
@media(max-width:760px){.two,.flow{grid-template-columns:1fr}.lg{columns:1}h1{font-size:32px}main{padding:0 16px 60px}}"""
note="Goodnotes stays ahead unless "+(", ".join(f"{a.lower()} counts {b}" for a,b in flips) or "the weights change a lot")+"." if flips else "Goodnotes stays first when any one weight moves by a quarter."
close=", ".join(sorted(set(dflip))) or "none"
html=f"""<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Notes app design</title><style>{css}</style></head><body>
<nav><div><a href="#today">The three apps</a><a href="#matrix">Comparison</a><a href="#ours">Our app</a><a href="#better">Better and worse</a><a href="#map">Decisions</a><a href="#reuse">OpenLeaf code</a><a href="#next">Next</a></div></nav><main>
<h1>Your notes app: the design</h1><p>Goodnotes' layout, with math that solves on the page, and the best parts of Notability and OpenLeaf. Private, for one person.</p>
<p><small>Nobody has run these apps. Scores are my judgment, a one or two point lead means little, based on official pages, pictures, reviews and OpenLeaf's code. Our scores are targets, since nothing is built yet.</small></p>
<h2 id="today">The three apps today</h2><p>Simplified drawings from official pictures, and from OpenLeaf's code. Example notes are made up.</p>{"".join(shot(f) for _,fs in draw.ALL['today'] for f in fs)}
<h2 id="matrix">Comparison matrix</h2><p>Each of {len(X.A)} areas is scored from 0 to 5, then weighted by what matters for handwritten class notes and math. {note}</p>{bars}
<div class="tw"><table class="num"><tr><th>Group</th><th>Weight</th><th>Goodnotes</th><th>Notability</th><th>OpenLeaf</th><th>Our target</th></tr>{grp}</table></div><p></p>
<div class="tw"><table class="mx"><tr><th>Area</th><th>Goodnotes</th><th>Notability</th><th>OpenLeaf</th><th>Ours</th></tr>{rows}</table></div><p><small>GN, NB and OL show where an idea comes from. P1 to P6 is the build phase, with P1 first.</small></p>
<h2 id="ours">Our app</h2><p>The bars, buttons and order follow Goodnotes. Colors, icons and covers are ours. These show the finished app. Each title says when that screen arrives. You can already try much of it in <a href="../mini/index.html">the mini app</a>.</p>{"".join(shot(f) for f in draw.ALL['ours'])}
<h2 id="better">Where ours should be better, and where it will be worse</h2><div class="two"><div><h3>Better</h3><ul>{li(BET)}</ul></div><div><h3>Worse</h3><ul>{li(WOR)}</ul></div></div>
<h2 id="map">Decision map</h2><p>An arrow means the first choice shapes the second. Select a box to see its options.</p>{dmap()}
<p>Choices that change if one weight moves by a quarter: <b>{close}</b>. I gave the scores and made the choices, so this shows they are consistent, not that they are right. The Mac tests will tell.</p>{"".join(dec(d) for d in X.D)}
<h2 id="reuse">What we take from OpenLeaf</h2><p>From reading all of its code. We start from its unreleased branch <code>gelistirme/faz-1</code>, which already fixes several serious bugs. Details are in <a href="openleaf-code-study.md">the code study</a>.</p><div class="tw"><table class="re"><tr><th>Part</th><th>Plan</th><th>Why</th></tr>{re}</table></div>
<h2 id="next">What happens next</h2>{flow}</main></body></html>"""
open("index.html","w",encoding="utf8",newline="\n").write(html); print(len(html))
