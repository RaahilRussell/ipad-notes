from html import escape as E
W,H=1194,834
I=dict(side="M4 5h16v14H4zM9 5v14",find="M4 10a6 6 0 1 0 12 0a6 6 0 1 0-12 0M15 15l5 5",ai="M12 3l2 7 7 2-7 2-2 7-2-7-7-2 7-2z",read="M5 4h10l4 4v12H5zM8 12h8M8 16h5",lasso="M4 8V4h4M11 4h3M17 4h3v4M20 11v3M20 17v3h-3M14 20h-3M8 20H4v-3M4 14v-3",pen="M4 20l2-6L16 4l4 4L10 18zM12 8l4 4",pencil="M5 19l1-5L16 4l4 4-10 10zM5 19l2-2",high="M4 21h9M7 15l8-10 5 4-8 10zM7 15l-1 4 6 0",tape="M3 11a7 7 0 1 0 14 0a7 7 0 1 0-14 0M7.5 11a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0-5 0M10 18h11v-4h-5",draw="M4 9a5 5 0 1 0 10 0a5 5 0 1 0-10 0M11 12h9v8h-9z",erase="M4 14L14 4l6 6-9 9H8zM9 9l6 6",text="M5 8V5h14v3M12 5v14M9 19h6",elem="M12 3a9 9 0 1 0 9 9h-5a4 4 0 0 1-4-4z",img="M4 5h16v14H4zM4 16l5-5 4 4 3-3 4 4",shape="M4 4h8v8H4zM16 11l5 9H11z",sticky="M4 4h16v10l-6 6H4zM20 14h-6v6",laser="M4 20l9-9M16 3v4M16 11v3M20 8h-3M12 8h1M20 4l-2 2",mic="M9 6a3 3 0 0 1 6 0v5a3 3 0 0 1-6 0zM5 11a7 7 0 0 0 14 0M12 18v3",down="M7 10l5 5 5-5",right="M10 7l5 5-5 5",addp="M5 4h9l5 5v11H5zM12 10v7M8.5 13.5h7",share="M12 15V4M8 8l4-4 4 4M6 12v8h12v-8",more="M5 12h.1M12 12h.1M19 12h.1",undo="M8 5L4 9l4 4M4 9h10a5 5 0 0 1 0 10h-4",redo="M16 5l4 4-4 4M20 9H10a5 5 0 0 0 0 10h4",home="M4 11l8-7 8 7v9H4z",x="M7 7l10 10M17 7L7 17",plus="M12 5v14M5 12h14",back="M20 12H4M10 6l-6 6 6 6",star="M12 4l2.5 5.3 5.5.7-4 4 1 6-5-3-5 3 1-6-4-4 5.500-.7z",lock="M6 11h12v9H6zM8 11V8a4 4 0 0 1 8 0v3",grid="M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z",gear="M8 12a4 4 0 1 0 8 0a4 4 0 1 0-8 0M12 3v3M12 18v3M3 12h3M18 12h3M6 6l2 2M16 16l2 2M18 6l-2 2M8 16l-2 2",folder="M3 6h7l2 3h9v11H3z",trash="M5 7h14M9 7V4h6v3M7 7l1 13h8l1-13",clock="M4 12a8 8 0 1 0 16 0a8 8 0 1 0-16 0M12 7v5l4 2",hand="M7 13V7M10 12V4M13 12V4M16 13V7M7 13l-3-2 4 9h7l1-7",learn="M5 4h14v16H5zM12 8l1 3 3 1-3 1-1 3-1-3-3-1 3-1z",pages="M8 3h11v14H8zM8 7H5v14h11v-4",play="M8 5l11 7-11 7z",mark="M7 4h10v16l-5-4-5 4z",up="M12 19V5M6 11l6-6 6 6",dn="M12 5v14M6 13l6 6 6-6",full="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5",moon="M19 14A8 8 0 1 1 10 5a7 7 0 0 0 9 9z",card="M4 7h12v13H4zM8 7V4h12v13h-4",cloud="M7 18h10a4 4 0 0 0 0-8 6 6 0 0 0-11 1 3.500 3.500 0 0 0 1 7z",bell="M6 17V11a6 6 0 0 1 12 0v6zM10 20h4",user="M8 8a4 4 0 1 0 8 0a4 4 0 1 0-8 0M4 20a8 8 0 0 1 16 0",pause="M8 5v14M16 5v14",list="M4 6h16M4 12h16M4 18h16",ruler="M3 8h18v8H3zM7 8v3M11 8v4M15 8v3M19 8v3")
class S:
    def __init__(s,title,w=W,h=H,bg="#fff"):
        s.t,s.w,s.h=title,w,h; s.o=[]; s.p=[]; s.r(0,0,w,h,bg)
    def r(s,x,y,w,h,f="#fff",rx=0,st="none",sw=1,sh=False,op=1): s.o.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{f}" stroke="{st}" stroke-width="{sw}"{" filter=\"url(#sh)\"" if sh else ""} opacity="{op}"/>')
    def tx(s,x,y,t,z=15,c="#26231F",w=400,a="start",f="system-ui,sans-serif",e=""): s.o.append(f'<text x="{x}" y="{y}" font-size="{z}" fill="{c}" font-weight="{w}" text-anchor="{a}" font-family="{f}" {e}>{E(t)}</text>')
    def hw(s,x,y,t,z=26,c="#26315e",op=1): s.tx(x,y,t,z,c,400,"start","Segoe Print,Bradley Hand,cursive",f'opacity="{op}"')
    def ic(s,n,cx,cy,c="#333",k=24,sw=1.8,f="none"): s.o.append(f'<path d="{I[n]}" transform="translate({cx-k/2} {cy-k/2}) scale({k/24})" fill="{f}" stroke="{c}" stroke-width="{3.4 if n=="more" else sw}" stroke-linecap="round" stroke-linejoin="round"/>')
    def c(s,x,y,r,f,st="none",sw=2): s.o.append(f'<circle cx="{x}" cy="{y}" r="{r}" fill="{f}" stroke="{st}" stroke-width="{sw}"/>')
    def ph(s,d,c="#333",sw=2,f="none",e=""): s.o.append(f'<path d="{d}" fill="{f}" stroke="{c}" stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round" {e}/>')
    def n(s,x,y,name,what):
        s.p.append((name,what)); k=len(s.p); s.c(x,y,12,"#D6336C","#fff"); s.tx(x,y+4.5,str(k),13,"#fff",700,"middle")
    def pill(s,x,y,w,h,t,f,c="#fff",z=15): s.r(x,y,w,h,f,h/2); s.tx(x+w/2,y+h/2+z*.35,t,z,c,600,"middle")
    def svg(s): return f'<svg viewBox="0 0 {s.w} {s.h}" role="img" aria-label="{E(s.t)}" xmlns="http://www.w3.org/2000/svg"><defs><filter id="sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="2" stdDeviation="5" flood-opacity=".2"/></filter></defs>{"".join(s.o)}</svg>'
def lines(s,x,y,w,h,step=34,c="#D8D5CC"):
    yy=y+90
    while yy<y+h-6: s.ph(f"M{x} {yy}h{w}",c,1); yy+=step
def page(s,x,y,w,h,f="#FFFEFA"): s.r(x,y,w,h,f,6,sh=True); lines(s,x,y,w,h)
def folder(s,x,y,c,t,sub="",w=130):
    s.ph(f"M{x} {y+14}q0-8 8-8h38l12 12h{w-66}q8 0 8 8v66q0 8-8 8h-{w-16}q-8 0-8-8z",c,1,c); s.tx(x+w/2,y+122,t,15,w=600,a="middle"); s.tx(x+w/2,y+141,sub,13,"#5F5A52",a="middle")
# ---------- today's apps
def gn_lib():
    s=S("Goodnotes library, simplified"); B="#2F6FDE"
    s.r(0,0,250,H,"#F5F6F8"); s.tx(28,70,"Goodnotes",26,w=600)
    for i,(k,t) in enumerate([("pages","Documents"),("star","Favorites"),("user","Shared"),("grid","Marketplace")]):
        y=110+i*48
        if i==0: s.r(14,y-18,222,40,"#DCE8FB",9)
        s.ic(k,38,y+2,B if i==0 else "#444",21); s.tx(62,y+7,t,16,w=600 if i==0 else 400)
    s.ic("find",1050,40); s.ic("bell",1100,40); s.c(1152,40,15,"#C9CED8")
    s.tx(290,96,"Documents",30,w=700); s.tx(290,140,"All",15,B,600); s.tx(330,140,"Documents",15,"#555"); s.tx(424,140,"Folders",15,"#555")
    s.pill(900,116,100,36,"+ New",B); s.ic("grid",1030,134); s.ic("more",1078,134); s.ic("cloud",1126,134)
    for i,(c,t) in enumerate([("#B79BE0","School"),("#58CDEE","Work"),("#42DB9C","Personal"),("#F18BC4","Projects"),("#F6C945","Travel"),("#EC6A6A","Recipes")]): folder(s,295+(i%5)*175,190+(i//5)*200,c,t,"Dec 12, 9:41")
    for i,c in enumerate(["#34466B","#8AA17C","#D9885B","#4F4B7A"]): x=470+i*175; s.r(x+12,392,100,122,c,8,sh=True); s.ic("star",x+98,406,"#fff",16); s.tx(x+62,538,["Biology","Calculus","Ideas","Journal"][i],15,w=600,a="middle"); s.tx(x+62,557,"Dec 20, 14:05",13,"#5F5A52",a="middle")
    s.n(222,110,"Sidebar","Four places only. Folders are not listed here."); s.n(494,134,"Filter","All, Documents or Folders."); s.n(900,112,"+ New","Opens a menu of tiles, then rows."); s.n(1140,116,"View, more, cloud","Grid or list, sorting, sync state."); s.n(300,186,"Folders","Any color plus an icon. Folders inside folders."); s.n(585,390,"Document","Cover, star, name menu and date."); return s
def gnbar(s,strip,bar,tile,icon,fill):
    s.r(0,0,W,62,strip); s.tx(18,16,"9:41",12,"#fff"); s.ic("home",34,42,"#fff",20)
    s.r(64,26,190,36,bar,8); s.r(64,46,190,16,bar); s.tx(82,49,"Biology",15,"#fff",600); s.ic("down",146,44,"#fff",16); s.ic("x",236,44,"#fff",14)
    s.tx(284,49,"Calculus",15,"#fff"); s.ic("x",408,44,"#fff",14); s.ph("M264 36v18M424 36v18","#ffffff66",1)
    if strip==T: s.ic("plus",450,44,"#fff",18)
    s.r(0,62,W,48,bar)
    for i,k in enumerate(["side","find","ai","read"]): s.ic(k,34+i*44,86,"#fff",23)
    for i,k in enumerate(["lasso","pen","erase","text","elem","img","shape","sticky","laser"]):
        x=377+i*44
        if k=="pen": s.r(x-18,68,36,36,tile,8); s.ic(k,x,86,icon,23,f=fill)
        else: s.ic(k,x,86,"#fff",23)
    s.ph("M778 74v24","#ffffff66",1); s.ic("mic",799,86,"#fff",23); s.ic("down",830,87,"#fff",16)
    for i,k in enumerate(["addp","share","more"]): s.ic(k,1072+i*44,86,"#fff",23)
def toolmenu(s,x,y,sel,style=False,cols=("#26231F","#1F5FA8","#B4472A","#3F7A57","#8A4FB0"),bg="#fff"):
    w=620 if style else 540; s.r(x,y,w,48,bg,14,sh=True)
    for i,k in enumerate(["pen","pencil","high","tape","draw"]):
        if i==0: s.r(x+8,y+6,36,36,sel,8)
        s.ic(k,x+26+i*42,y+24,"#333",22)
    s.ph(f"M{x+222} {y+12}v24","#ccc",1)
    for i,q in enumerate([2.5,4.5,7]):
        if i==1: s.c(x+246+i*36,y+24,14,"#E6E3E6")
        s.c(x+246+i*36,y+24,q,"#26231F")
    s.ph(f"M{x+342} {y+12}v24","#ccc",1)
    for i,c in enumerate(cols):
        if i==1: s.c(x+364+i*30,y+24,13.5,"none",c)
        s.c(x+364+i*30,y+24,10,c)
    s.ic("plus",x+518,y+24,"#555",18)
    if style: s.ph(f"M{x+540} {y+12}v24","#ccc",1); s.ph(f"M{x+554} {y+24}q8-12 16 0t16 0","#333",2.5); s.ic("down",x+602,y+25,"#555",15)
def undo(s,x,y,bg="#fff"): s.r(x,y,92,48,bg,14,sh=True); s.ic("undo",x+25,y+24,"#333",22); s.ic("redo",x+67,y+24,"#bbb",22)
def bio(s,x,y): s.hw(x,y,"Cell respiration",32); s.hw(x,y+58,"glucose + oxygen  →  energy",24,"#B4472A"); s.hw(x,y+102,"1. glycolysis, in the cytoplasm",22); s.hw(x,y+136,"2. Krebs cycle, in mitochondria",22)
def gn_ed():
    s=S("Goodnotes editor, simplified",bg="#ECEDEF"); page(s,197,122,800,712,"#FBF7EA"); bio(s,270,240); gnbar(s,"#2A4E82","#3662A6","#fff","#1E3E6E","#7FE0F2"); undo(s,16,122); toolmenu(s,327,122,"#CDEFF6")
    s.n(250,30,"Tabs","Every open document."); s.n(188,72,"Left group","Sidebar, Search, AI, Read Only."); s.n(355,70,"Tool group","Lasso, Writing, Eraser, Text, Elements, Image, Shapes, Sticky, Laser. The order varies between pictures."); s.n(848,72,"Mic and accessories","Recording, zoom window, ruler, timer."); s.n(1050,72,"Right group","Add page, Share, More."); s.n(108,122,"Undo and redo","In their own box."); s.n(867,122,"Tool menu","Pen types, sizes and colors. Can sit on any edge."); return s
def nb_lib():
    s=S("Notability library, simplified"); B="#4478FC"
    s.r(0,0,300,H,"#F4F5F8"); s.ic("gear",36,42); s.r(20,72,260,40,"#fff",10,"#D9DBE3"); s.ic("find",42,92,"#777",19); s.tx(64,97,"Search",15,"#777")
    s.r(16,130,268,42,"#E3E5EC",9); s.ic("pages",40,151,"#333",20); s.tx(66,156,"Notes",16,w=700); s.tx(268,156,"792",15,a="end"); s.ic("img",40,196,"#444",20); s.tx(66,201,"Gallery",16)
    s.tx(24,250,"Folders",14,"#4B5168",600); s.ic("plus",266,245,"#555",18)
    for i,(d,c,t) in enumerate([(0,"#D58AF0","Chemistry"),(0,"#F98A3C","Interviews"),(0,"#4B8A2E","Anatomy"),(0,"#2E55C9","Algebra"),(0,"","Personal"),(1,"#8F5BF2","Recipes"),(1,"#F9A8BF","Apartment"),(1,"#0E927A","Planner")]):
        y=288+i*42
        if t=="Recipes": s.r(40,y-20,244,40,"#E3E5EC",9)
        if c: s.c(42+d*24,y,7,c)
        else: s.ic("down",42,y,"#555",18)
        s.tx(60+d*24,y+5,t,16,w=700 if t=="Recipes" else 400)
    s.ic("more",1010,44); s.r(1044,24,120,40,B,10); s.tx(1104,50,"+ New",17,"#fff",600,"middle"); s.tx(340,110,"Recipes",30,w=800,f="Georgia,serif")
    for i in range(6):
        x=340+(i%3)*280; y=140+(i//3)*310; s.r(x,y,250,280,"#fff",12,sh=True); s.r(x,y,250,205,["#FBF3D5","#20242B","#EAF7F2","#CFA27C","#F3F3F3","#DCE9D8"][i],12)
        s.hw(x+18,y+46,["Dumplings","Honey cake","Teriyaki","Pinterest","Pastries","Holiday"][i],22,"#fff" if i==1 else "#333")
        for j in range(4): s.ph(f"M{x+20} {y+78+j*26}h{190-j*22}","#9aa" ,2)
        s.tx(x+14,y+236,["Dumplings","Honey cake","Teriyaki","Pinterest","Pastries","Holiday"][i],17,w=700); s.tx(x+14,y+260,"Nov 18",14,"#6B7080")
        if i in(0,5): s.r(x+206,y+12,32,32,"#fff",7); s.ic("star",x+222,y+28,"#F28A1C",20,f="#F28A1C")
    s.n(282,84,"Search","Always visible."); s.n(282,232,"Folder tree","Up to 6 levels, each with a color."); s.n(1160,24,"+ New","One tap opens a blank page."); s.n(338,140,"Note card","Shows the page itself, not a cover."); s.n(36,20,"Settings","The gear also holds recently deleted notes."); return s
def nb_ed():
    s=S("Notability editor, simplified",bg="#fff"); lines(s,60,40,1074,794); bio(s,120,240)
    for x,w in[(18,48),(316,540),(948,228)]: s.r(x,24,w,48,"#fff",11,sh=True)
    s.ic("back",42,48)
    for i,k in enumerate(["pen","pencil","high","erase","text","lasso","img","mic"]): s.ic(k,344+i*52,48,"#C23127" if i==0 else "#555B6E",23,f="#C23127" if i==0 else "none")
    s.ph("M752 36v24","#ccc",1); s.ic("hand",782,48,"#555B6E",23); s.ic("right",830,48,"#555B6E",20)
    for i,k in enumerate(["undo","redo","more","learn","pages"]): s.ic(k,972+i*44,48,"#bbb" if k=="redo" else "#555B6E",22)
    s.r(356,82,460,46,"#fff",11,sh=True)
    for i,c in enumerate(["#26231F","#C23127","#4478FC","#3F9C5B"]):
        if i==1: s.c(384+i*36,105,15,"none",c)
        s.c(384+i*36,105,11,c)
    s.c(530,105,11,"#E8E9EE"); s.ic("plus",530,105,"#555",14); s.ph("M558 92v26","#ccc",1)
    for i,q in enumerate([2,4,6]): s.c(584+i*38,105,14,"#F0F1F5","#4478FC" if i==1 else "none"); s.c(584+i*38,105,q,"#333")
    s.ph("M692 92v26","#ccc",1); s.ph("M712 105q9-13 18 0t18 0","#333",2.500); s.ic("down",776,105,"#555",16)
    s.n(18,24,"Back","No tabs row."); s.n(316,24,"Toolbox","One floating card. More tools behind the arrow."); s.n(356,130,"Style row","Color, size and line style together."); s.n(1176,24,"Right card","Undo, More, Learn, page manager."); s.n(1120,300,"Page","Runs behind the cards, so almost the whole screen is paper."); return s
def ol_lib():
    G="#24483F"; s=S("OpenLeaf library, simplified",bg="#EFEBE2"); s.r(0,0,272,H,"#F4F0E7"); s.r(20,28,30,30,G,8); s.tx(62,51,"OpenLeaf",22,w=600,f="Georgia,serif")
    for i,(k,t,m) in enumerate([("pages","Documents","12"),("star","Favorites","3"),("trash","Trash","1")]):
        y=100+i*44
        if i==0: s.r(12,y-20,248,40,"#DDE0D6",10)
        s.ic(k,38,y,G,20); s.tx(62,y+5,t,16); s.tx(248,y+5,m,14,"#5A5F58",a="end")
    s.tx(24,250,"FOLDERS",12,"#8E9189",600)
    for i,t in enumerate(["School","Work"]): s.ic("folder",38,284+i*42,"#5A5F58",20); s.tx(62,289+i*42,t,16)
    s.tx(24,382,"+ New folder",15,G,600); s.c(38,790,17,"#E9E4D8"); s.tx(64,787,"Saved on this iPad",13); s.tx(64,804,"12 documents",12,"#8E9189"); s.ic("cloud",240,790,G,22)
    s.tx(304,60,"Documents",28,w=600,f="Georgia,serif"); s.ic("moon",990,50,G,22); s.ic("list",1036,50,G,22); s.pill(1066,30,100,40,"+ New",G,"#F5F2E8"); s.r(304,88,862,42,"#FBF9F4",12,"#DAD5C9"); s.ic("find",326,109,"#8E9189",18); s.tx(348,114,"Search notes",15,"#8E9189"); s.tx(304,168,"RECENTLY EDITED",12,"#8E9189",600)
    for i,(a,b,t) in enumerate([("#2F5A4E","#F4EEDF","Biology"),("#34466B","#F4EEDF","Calculus"),("#6B4630","#F4EEDF","Journal"),("#C49A6C","#F4EEDF","Ideas"),("#7A2E3A","#F4EEDF","History"),("#8F918A","#F4EEDF","Quick note")]):
        x=304+(i%4)*218; y=190+(i//4)*310; s.r(x,y,170,226,a,10,sh=True); s.r(x,y,14,226,"#00000033",4); s.r(x+32,y+44,118,58,b,3); s.tx(x+91,y+78,t,15,w=600,a="middle",f="Georgia,serif"); s.tx(x,y+252,t,16,w=600); s.tx(x,y+272,"4 pages · Today",13,"#8E9189")
        if i==0: s.ic("star",x+152,y+18,"#F3D77A",20,f="#F3D77A")
    s.n(262,80,"Sidebar","272 wide, with counts."); s.n(200,382,"Folders","One level only."); s.n(262,770,"Status and backup","The backup menu is also the settings menu."); s.n(1166,86,"Search","Finds notebooks, not pages."); s.n(304,190,"Covers","Realistic, with a readable label."); s.n(440,460,"Captions","Too faint in light mode, at 2.7 to 1."); return s
def ol_ed():
    G="#24483F"; s=S("OpenLeaf editor, simplified",bg="#EFEBE2"); page(s,157,150,880,684); bio(s,260,270)
    s.tx(20,46,"‹ Library",16,G,600); s.tx(560,38,"Biology",18,w=600,a="middle",f="Georgia,serif"); s.tx(560,58,"Page 1 of 4 ⌄",13,"#8E9189",a="middle")
    for i,k in enumerate(["grid","up","dn","addp","mark","share","moon","pen","full","more"]): s.ic(k,804+i*40,42,G,20)
    s.r(231,78,732,58,"#FBF9F4",29,sh=True)
    for i,k in enumerate(["pen","high","tape","erase","sticky","img","lasso","ruler"]):
        if i==0: s.c(266,107,21,"#DCE3DC")
        s.ic(k,266+i*46,107,G if i==0 else "#5A5F58",21)
    s.ph("M618 92v30","#ccc",1)
    for i,c in enumerate(["#1E2321","#2E4A7A","#2F6B4F","#7A2E42","#B98A2E"]):
        if i==0: s.c(644+i*34,107,15,"none",c)
        s.c(644+i*34,107,11.5,c)
    s.c(814,107,12,"#D9A0C8","#6FA8D9",4); s.ph("M842 92v30","#ccc",1); s.ic("undo",874,107,G,21); s.ic("redo",922,107,"#bbb",21)
    s.n(500,42,"Page number","Tap it and type a page."); s.n(784,24,"Top bar","Ten small buttons on the right."); s.n(231,78,"Toolbar","Large, well-spaced tools and colors."); s.n(960,78,"Undo and redo","In the same bar."); s.n(1037,240,"Page","One at a time, with space lost on both sides."); return s
# ---------- ours
T="#3B2A45";M="#553C63";AC="#B4472A";PK="#F6D9CE";P="#FBF8F2";BG="#F1ECE4";CAP="#5F5A52";MB="#1F5FA8"
def cover(s,x,y,c,t,k=1,sub="24 pages · Today",star=False,lock=False):
    s.r(x,y,132*k,176*k,c,9,sh=True); s.r(x,y,11*k,176*k,"#00000030",4); s.r(x+26*k,y+34*k,90*k,46*k,"#FBF3E4",4); s.tx(x+71*k,y+61*k,t,14*k,w=600,a="middle",f="Georgia,serif")
    if star: s.ic("star",x+117,y+16,"#FFD979",18,f="#FFD979")
    if lock: s.ic("lock",x+24,y+158,"#fff",18)
    if sub: s.tx(x,y+200,t,15,w=600); s.ic("down",x+t.__len__()*8.500+14,y+195,CAP,14); s.tx(x,y+219,sub,13,CAP)
def our_side(s):
    s.r(0,0,272,H,P); s.tx(26,62,"Notes",25,w=600,f="Georgia,serif")
    for i,(k,t) in enumerate([("home","Home"),("pages","Documents"),("star","Favorites"),("folder","Unfiled"),("trash","Trash")]):
        y=106+i*44
        if i==1: s.r(12,y-20,248,40,PK,10)
        s.ic(k,38,y,M,21); s.tx(62,y+5,t,16,w=600 if i==1 else 400)
    s.tx(26,350,"FOLDERS",12,CAP,700); s.ic("plus",242,346,M,18)
    for i,(d,c,t) in enumerate([(0,"#7C9BD6","School"),(1,"#6FB59B","Biology"),(1,"#E0A24A","Calculus"),(0,"#C77BA6","Personal")]):
        y=384+i*40; s.ic("folder",40+d*22,y,c,20,f=c); s.tx(62+d*22,y+5,t,16)
    s.c(32,764,5,"#3F7A57"); s.tx(46,769,"Saved · backed up 9:32",13,CAP); s.ic("gear",34,804,M,20); s.tx(56,809,"Settings",15)
def our_lib():
    s=S("Our library (first version)",bg=BG); our_side(s); s.r(800,22,280,40,"#fff",12,"#D8D1C5"); s.ic("find",822,42,CAP,18); s.tx(844,47,"Search everything",15,CAP); s.ic("cloud",1124,42,M,22)
    s.tx(304,108,"Documents",30,w=600,f="Georgia,serif"); s.r(304,128,82,34,PK,17); s.tx(345,150,"All",15,M,600,"middle"); s.tx(440,150,"Documents",15,CAP,a="middle"); s.tx(530,150,"Folders",15,CAP,a="middle")
    s.r(930,124,124,42,AC,12); s.tx(976,151,"+ New",16,"#fff",600,"middle"); s.ph("M1018 132v26","#ffffff88",1); s.ic("down",1036,145,"#fff",16); s.ic("grid",1090,145,M,21); s.ic("more",1138,145,M,21)
    for i,(c,t) in enumerate([("#7C9BD6","School"),("#C77BA6","Personal"),("#6FB59B","Work")]): folder(s,304+i*175,190,c,t,["8 notes","12 notes","5 notes"][i],132)
    cover(s,829,190,"#553C63","Quick note",sub="2 pages · Today")
    for i,(c,t,a,b) in enumerate([("#2F5B66","Biology",1,0),("#A65A3A","Calculus",0,0),("#6B4630","Journal",0,1),("#7A2E3A","History",0,0),("#8C8570","Ideas",0,0)]): cover(s,304+i*175,450,c,t,1,["24 pages · Today","61 pages · Today","9 pages · Yesterday","40 pages · Dec 20","6 pages · Dec 18"][i],a,b)
    s.n(258,350,"Folder tree","Goodnotes' folders, now visible in the sidebar like Notability."); s.n(258,744,"Safety line","Says when notes were last saved and backed up. From OpenLeaf."); s.n(800,20,"One search","Pages, handwriting, PDFs and audio."); s.n(930,122,"+ New, split","Tap for a blank note. Tap the arrow for the full menu."); s.n(304,190,"Colored folders","Same as Goodnotes."); s.n(304,450,"Covers","Our own designs, in OpenLeaf's spirit, with darker captions."); return s
def our_new():
    s=our_lib(); s.t="New menu and new notebook (first version)"; s.p=[]; s.o=[o for i,o in enumerate(s.o) if "#D6336C" not in o and not(i and "#D6336C" in s.o[i-1])]; s.r(0,0,W,H,"#000",op=.28)
    s.r(800,172,254,470,P,16,sh=True)
    for i,(k,t) in enumerate([("pages","Notebook"),("text","Text Doc"),("shape","Whiteboard"),("dn","Import"),("mic","Record"),("grid","Math Page")]):
        x=812+(i%2)*117; y=184+(i//2)*82; s.r(x,y,111,74,"#fff",11,"#E5DED2"); s.ic(k,x+55,y+27,M,22); s.tx(x+55,y+58,t,13,w=600,a="middle")
    for i,(k,t) in enumerate([("card","Study Set"),("read","Scan"),("img","Photo"),("folder","Folder"),("share","Move from another app")]): y=452+i*37; s.ic(k,832,y,M,18); s.tx(854,y+5,t,15)
    s.r(110,130,660,560,P,20,sh=True); s.tx(140,176,"New notebook",22,w=600,f="Georgia,serif"); cover(s,140,206,"#2F5B66","Biology",1.32,sub=""); s.tx(227,470,"Lined · Letter · Cream",13,CAP,a="middle")
    s.r(350,206,390,42,"#fff",10,"#D8D1C5"); s.tx(366,233,"Biology",16)
    s.tx(350,280,"COVER",12,CAP,700)
    for i,c in enumerate(["#2F5B66","#A65A3A","#6B4630","#7A2E3A","#553C63","#8C8570","#D9C7A6"]): s.r(350+i*54,292,42,56,c,6,AC if i==0 else "none",3)
    s.tx(350,382,"PAPER",12,CAP,700)
    for i,t in enumerate(["Lined","Grid","Dotted","Cornell","Graph"]):
        x=350+i*78; s.r(x,394,64,80,"#FFFEFA",6,AC if i==0 else "#D8D1C5",3 if i==0 else 1); s.tx(x+32,494,t,13,a="middle")
        if i==2:
            for a in range(4):
                for b in range(5): s.c(x+14+a*12,406+b*14,1.2,"#999")
        else:
            for j in range(5): s.ph(f"M{x+6} {406+j*14}h52","#bbb",1)
        if i in(1,4):
            for j in range(4): s.ph(f"M{x+14+j*12} 400v68","#bbb",1)
        if i==3: s.ph(f"M{x+20} 400v54M{x+6} 454h52","#C77",1.500)
    s.tx(350,534,"SIZE",12,CAP,700); s.r(350,546,186,38,"#fff",10,"#D8D1C5"); s.tx(364,570,"Letter, portrait",15); s.tx(556,534,"PAPER COLOR",12,CAP,700)
    for i,c in enumerate(["#fff","#FBF3DF","#DAD8D3","#2A2824"]): s.c(572+i*40,565,14,c,AC if i==1 else "#B9B2A6",2)
    s.tx(560,650,"Cancel",16,AC,600); s.pill(640,626,100,40,"Create",AC)
    s.n(800,172,"Goodnotes' tiles","Notebook, Text Doc, Whiteboard, Import, Record. We add Math Page."); s.n(140,206,"Live preview","The cover changes as you choose. From OpenLeaf."); s.n(730,292,"Covers","Seven here, 14 planned. Can be changed later, unlike OpenLeaf."); s.n(740,394,"Paper","Each page can use a different one, as in Goodnotes."); s.n(740,626,"Create","Quick notes skip this sheet and use your last choices."); return s
def our_ed():
    s=S("Our editor (first version, except handwritten math)",bg=BG); page(s,197,122,800,712); bio(s,270,240); s.hw(270,440,"24 × 3 =",26); s.hw(396,440,"72",26,MB); gnbar(s,T,M,PK,M,"none"); undo(s,16,122); toolmenu(s,287,122,PK,True); s.r(1054,776,124,40,"#26231FDD",20); s.tx(1116,801,"3 of 24",15,"#fff",600,"middle")
    s.n(250,30,"Tabs","Same place as Goodnotes. Hides when one document is open."); s.n(188,72,"Left group","Sidebar, Search, AI, Read Only. Same order."); s.n(355,70,"Tool group","The same nine tools in the same places. Hold one to see its name."); s.n(848,72,"Mic and accessories","Record, zoom window, ruler, timer."); s.n(1050,72,"Right group","Add page, Share, More."); s.n(108,122,"Undo and redo","Covers images, tape and page changes too."); s.n(907,122,"Style","Notability's line style, added to Goodnotes' menu."); s.n(440,405,"Math on the page","Answers appear in blue, beside your writing."); s.n(1178,776,"Page number","Tap it and type a page, as in OpenLeaf."); return s
def our_compact():
    s=S("Our editor, Compact mode (your call after the mini app)",bg="#FFFEFA"); lines(s,0,20,W,H-20); bio(s,120,240)
    for x,w in[(16,136),(247,700),(1010,168)]: s.r(x,22,w,48,P,14,sh=True)
    for i,k in enumerate(["home","side","find"]): s.ic(k,42+i*42,46,M,22)
    for i,k in enumerate(["lasso","pen","high","erase","text","img","shape","mic","more"]):
        if i==1: s.r(251+42+2,28,36,36,PK,8)
        s.ic(k,271+i*42,46,M,22)
    s.ph("M632 34v24","#ccc",1)
    for i,q in enumerate([2.500,4.500,7]): s.c(656+i*32,46,q,"#26231F")
    s.ph("M744 34v24","#ccc",1)
    for i,c in enumerate(["#26231F","#1F5FA8","#B4472A","#3F7A57"]): s.c(768+i*32,46,10,c)
    s.ic("plus",894,46,CAP,16); s.ic("down",924,46,CAP,16)
    for i,k in enumerate(["undo","redo","share","more"]): s.ic(k,1034+i*40,46,"#bbb" if k=="redo" else M,21)
    s.r(1054,776,124,40,"#26231FDD",20); s.tx(1116,801,"3 of 24",15,"#fff",600,"middle")
    s.n(16,22,"Three light cards","Notability's idea. The page runs behind them."); s.n(340,72,"Everyday tools","The rest are under More. You choose which."); s.n(760,72,"Size and color","In the same row, so there is only one."); s.n(1120,240,"Page","Removes about 88 points of fixed bars. The cards still float over the page."); return s
def our_math():
    s=S("Math on the page (typed first, handwritten in P3)",bg=BG); s.r(60,122,1074,712,"#FFFEFA",6,sh=True)
    for x in range(88,1134,28): s.ph(f"M{x} 122v712","#E7E3DA",1)
    for y in range(150,834,28): s.ph(f"M60 {y}h1074","#E7E3DA",1)
    gnbar(s,T,M,PK,M,"none"); s.hw(110,200,"a = 2",28); s.hw(110,262,"y = ax² − 3",28); s.hw(110,324,"24 × 3 =",28); s.hw(248,324,"72",28,MB); s.hw(110,386,"42 m + 143 ft =",28); s.hw(362,386,"85.59 m",28,MB); s.hw(110,448,"x + 1O =",28); s.ph("M172 460h30",MB,2.5,e='stroke-dasharray="2 5"')
    s.r(160,174,36,36,"none",6,AC,2); s.r(108,482,300,52,P,14,sh=True); s.ph("M130 508h210","#D8D1C5",5); s.ph("M130 508h105",AC,5); s.c(235,508,12,AC,"#fff",3); s.tx(376,514,"2.0",17,w=700,a="middle")
    s.r(108,560,372,196,P,16,sh=True); s.tx(128,592,"Read as",13,CAP); s.tx(190,592,"24 × 3",16,w=600); s.tx(128,634,"= 72",27,MB,700); s.pill(300,608,76,32,"Exact",PK,M,14); s.tx(420,629,"Decimal",14,CAP,a="middle")
    for i,t in enumerate(["Insert","Copy","LaTeX","Graph","Fix"]): s.r(122+i*70,654,64,34,"#fff",9,"#D8D1C5"); s.tx(154+i*70,676,t,14,M,600,"middle")
    s.tx(128,728,"Show steps",15,AC,600)
    s.r(600,170,480,440,"#fff",16,sh=True); s.tx(622,204,"y = ax² − 3",17,w=600); s.ic("full",1050,198,M,18)
    for i in range(-5,6): s.ph(f"M{840+i*40} 224v360","#EDEAE3",1)
    for i in range(-4,6): s.ph(f"M620 {400+i*36}h440","#EDEAE3",1)
    s.ph("M620 400h440M840 224v360","#8d877c",1.500); pts=[(840+x/10*40,400-(2*(x/10)**2-3)*36) for x in range(-20,21)]; pts=[p for p in pts if 226<p[1]<586]; s.ph("M"+"L".join(f"{a:.0f} {b:.0f}" for a,b in pts),MB,3.500)
    for q in(-1.2247,1.2247): s.c(840+q*40,400,5.500,AC,"#fff")
    s.tx(896,392,"1.22",14,AC,600); s.tx(852,524,"(0, −3)",14,CAP)
    s.n(92,190,"Variables","Set a letter once and use it below."); s.n(300,300,"Solves on =","The answer sits beside your ink and never replaces it."); s.n(510,378,"Units","Mixed units convert by themselves."); s.n(204,474,"Doubtful symbol","Blue dots: tap to say if it is a zero or a letter O."); s.n(408,482,"Number slider","Tap a number and slide. Everything using it updates."); s.n(480,562,"Math card","Shows what was read, so a mistake is easy to spot."); s.n(1080,170,"Live graph","Stays on the page. Marks where it crosses zero."); return s
def our_audio():
    s=S("Recording and replay (P3), transcript (P4)",bg=BG); page(s,60,122,700,712); gnbar(s,T,M,PK,M,"none"); s.hw(110,240,"Cell respiration",32); s.hw(110,298,"glucose + oxygen → energy",24,"#B4472A"); s.r(104,322,362,42,PK,8); s.hw(110,350,"1. glycolysis, in the cytoplasm",22); s.hw(110,384,"2. Krebs cycle, in mitochondria",22,op=.28); s.hw(110,418,"3. electron transport",22,op=.28)
    s.r(150,752,520,58,P,18,sh=True); s.tx(174,787,"1.0×",15,M,600); s.ic("undo",232,781,M,20); s.c(278,781,20,AC); s.ic("pause",278,781,"#fff",18); s.ic("redo",324,781,M,20); s.ph("M356 781h214","#D8D1C5",5); s.ph("M356 781h84",AC,5); s.c(440,781,8,AC)
    for q in(372,398,440,486,530): s.ph(f"M{q} 768v-6",M,3)
    s.tx(650,787,"12:40",14,CAP,a="end")
    s.r(790,110,404,724,P); s.tx(816,152,"Transcript",20,w=600,f="Georgia,serif"); s.tx(1168,152,"Summary",15,AC,600,"end")
    for i,(a,b,c) in enumerate([("11:58","So the first stage happens","outside the mitochondria."),("12:40","That stage is glycolysis. It","splits glucose into two."),("13:15","Then the Krebs cycle takes","over, inside the matrix."),("14:02","Remember the location. It","will be on the test.")]):
        y=196+i*96
        if i==1: s.r(804,y-22,376,84,PK,12)
        s.tx(820,y+4,a,14,MB,600); s.tx(880,y+4,b,16); s.tx(880,y+28,c,16)
    s.pill(816,768,180,42,"Make flashcards",AC)
    s.n(466,322,"Tap a word","Jumps the audio to when you wrote it. From Notability."); s.n(420,400,"Faded ink","What you had not written yet. From Goodnotes."); s.n(150,752,"Player","Marks above the bar show where you wrote."); s.n(1180,270,"Transcript","Made on the device, even from an old recording."); s.n(996,768,"Next step","Turns the lecture into cards, after a preview."); return s
def our_find():
    s=S("Pages (P1), search (P2) and split view (later)",bg=BG); gnbar(s,T,M,PK,M,"none"); s.r(0,110,300,724,P)
    for i,t in enumerate(["Pages","Outline","Marks","Audio"]):
        if i==0: s.r(12,122,68,32,PK,10)
        s.tx(46+i*70,143,t,14,M if i==0 else CAP,600,"middle")
    s.tx(20,184,"All pages ⌄",14,M,600); s.tx(280,184,"Select",14,AC,600,"end")
    for i in range(6):
        x=24+(i%2)*134; y=200+(i//2)*200; s.r(x,y,118,154,"#FFFEFA",5,AC if i==2 else "#D8D1C5",3 if i==2 else 1); 
        if i==5: s.ic("plus",x+59,y+77,CAP,30)
        else:
            for j in range(6): s.ph(f"M{x+14} {y+28+j*18}h{88-(j*13)%40}","#9A93A8",2)
            if i in(0,3): s.ic("mark",x+100,y+12,AC,18,f=AC)
        s.tx(x+59,y+174,"Add page" if i==5 else str(i+1),13,CAP,a="middle")
    for x,t in((312,"Biology"),(758,"Textbook.pdf")): s.r(x,122,424,712,"#FFFEFA",6,sh=True); lines(s,x,122,424,712); s.tx(x+20,154,t,15,CAP,600)
    s.r(742,440,10,60,"#B9B2A6",5); s.r(340,226,152,40,"#FFE9A8",6); s.hw(346,254,"glycolysis",26); s.hw(346,310,"splits glucose",24)
    for j in range(9): s.ph(f"M790 {200+j*30}h{350-(j*37)%90}","#A9A297",3)
    s.r(788,250,240,20,"#CFE3F7",3); s.ph("M790 260h236","#6b6459",3)
    s.r(420,300,430,330,P,18,sh=True); s.r(436,316,398,40,"#fff",11,"#D8D1C5"); s.ic("find",456,336,CAP,18); s.tx(478,341,"glycolysis",16); s.tx(820,341,"5 pages",13,CAP,a="end")
    for i,(a,b) in enumerate([("Biology · page 3","Handwriting"),("Textbook.pdf · page 112","PDF text"),("Lecture 4 · 12:40","Recording")]):
        y=374+i*82
        if i==0: s.r(436,y,398,74,PK,10)
        s.r(446,y+8,44,58,"#FFFEFA",4,"#D8D1C5"); s.ph(f"M453 {y+24}h28M453 {y+36}h20M453 {y+48}h26","#9A93A8",2); s.tx(504,y+32,a,16,w=600); s.tx(504,y+54,b,14,CAP)
    s.n(290,122,"Sidebar","Goodnotes' page panel, with Notability's page filters."); s.n(850,300,"Search","Opens the exact page. Covers ink, PDFs and recordings."); s.n(492,222,"Marked match","Highlighted where you wrote it."); s.n(747,424,"Two documents","Side by side in one window. Drag the bar to resize."); s.n(1180,122,"PDF beside notes","Copy a line across, with a link back to its page."); return s
def our_study():
    s=S("Study cards (P4)",bg=BG); s.r(0,0,W,64,M); s.ic("back",34,34,"#fff"); s.tx(597,41,"Biology · cell respiration",18,"#fff",600,"middle"); s.tx(1164,41,"7 of 20",15,"#fff",a="end"); s.r(0,64,W,6,"#DCD3CB"); s.r(0,64,418,6,AC)
    s.r(247,120,700,470,P,24,sh=True); s.tx(597,190,"Where does glycolysis happen?",25,w=600,a="middle",f="Georgia,serif"); s.ph("M297 224h600","#D8D1C5",1); s.hw(460,320,"in the cytoplasm",32); s.r(447,374,300,130,"#FFFEFA",8,"#D8D1C5"); s.hw(466,436,"1. glycolysis,",22); s.hw(466,470,"in the cytoplasm",22); s.tx(597,546,"From Biology, page 3",15,AC,600,"middle")
    for i,(a,b,c) in enumerate([("Again","1 min","#B3261E"),("Hard","1 day","#8A5A12"),("Good","3 days","#2E6B47"),("Easy","8 days","#1F5FA8")]): x=247+i*178; s.r(x,630,166,72,"#fff",14,c,2); s.tx(x+83,662,a,18,c,700,"middle"); s.tx(x+83,686,b,14,CAP,a="middle")
    s.tx(597,762,"Space flips the card. Keys 1 to 4 rate it.",15,CAP,a="middle")
    s.n(950,120,"Card","Text, picture or your own handwriting."); s.n(750,374,"Your real ink","The answer is a piece of your page, not retyped."); s.n(700,541,"Source link","Goes back to that page."); s.n(247,630,"Rating","Sets when the card returns. Dates here are examples."); return s
ALL=dict(today=[("Goodnotes",[gn_lib,gn_ed]),("Notability",[nb_lib,nb_ed]),("OpenLeaf",[ol_lib,ol_ed])],ours=[our_ed,our_compact,our_math,our_lib,our_new,our_find,our_audio,our_study])
