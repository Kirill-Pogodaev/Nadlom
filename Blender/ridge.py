"""Blender source for the Nadlom ridge expansion. Coordinates use game Y-up."""
import bpy, bmesh, random, math
from mathutils import Vector, Matrix
from math import sin,cos,pi
from pathlib import Path
out=Path(__file__).resolve().parents[1]/"assets"/"ridge"
steel='364654'; coal='1a2830'; teal='128987'; ochre='f4a31d'; ice='e8e4cc'; rust='a04d2e'; red='e33724'; pine='214934'; timber='a65d32'; end='e8b771'; lamp='70ffcf'
def xyz(v): return Vector((v[0],-v[2],v[1]))
def start():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    random.seed(125)
    global groups,materials,panels,section
    panels=False;section=""
    groups={}; materials={}
    group('Landscape')
def group(name,origin=(0,0,0)):
    global target,section
    section=name
    target=groups.setdefault(name,[[],[],[],xyz(origin)])
def mat(c):
    if c in materials:return materials[c]
    m=bpy.data.materials.new(c); m.use_nodes=True
    rgb=tuple((i/255)**2.2 for i in bytes.fromhex(c))+(1,)
    bs=m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value=rgb
    bs.inputs['Roughness'].default_value=.64
    if c in (steel,coal,teal):bs.inputs['Metallic'].default_value=.32
    if c==lamp:
        bs.inputs['Emission Color'].default_value=rgb
        bs.inputs['Emission Strength'].default_value=1.6
    m.diffuse_color=rgb; materials[c]=m
    return m
def mesh(verts,faces,c):
    v,f,colors,o=target
    n=len(v)
    v.extend([xyz(p)-o for p in verts])
    for face in faces:
        f.append([n+i for i in face]); colors.append(c)
def bar(a,b,w,d,c,roundness=0,top=1):
    a,b=Vector(a),Vector(b); axis=(b-a).normalized()
    u=axis.cross(Vector((0,1,0))).normalized() if abs(axis.y)<.99 else Vector((1,0,0))
    v=axis.cross(u)
    ring=[(cos(i*2*pi/roundness),sin(i*2*pi/roundness)) for i in range(roundness)] if roundness else [(-1,-1),(1,-1),(1,1),(-1,1)]
    n=len(ring)
    vs=[p+(u*x*w+v*y*d)*r*.5 for p,r in [(a,1),(b,top)] for x,y in ring]
    if panels and not roundness and top==1 and not section.startswith(("Tire","Rotor","Roll")):
        old=target
        tag=section+"Panel%04d"%len(groups)
        groups[tag]=[[],[],[],xyz((a+b)*.5)]
        globals()['target']=groups[tag]
    else:old=None
    mesh(vs,[list(reversed(range(n))),list(range(n,n*2))]+[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)],c)
    if old:globals()["target"]=old
def box(x,y,z,w,h,d,c):
    bar((x,y-h*.5,z),(x,y+h*.5,z),w,d,c)
def tube(a,b,d,c,n=12,top=1):bar(a,b,d,d,c,n,top)
def solid(x,y,z,w,h,d,c):
    global target
    old=target
    group('Solid%03d'%len(groups),(x,y,z))
    box(x,y,z,w,h,d,c)
    target=old
from random import uniform as U, choice as pick
import json,sys
def finish(name):
    for label,(verts,faces,colors,o) in groups.items():
        if not verts: continue
        data=bpy.data.meshes.new(label)
        data.from_pydata(verts,[],faces); data.update()
        ob=bpy.data.objects.new(label,data); bpy.context.collection.objects.link(ob)
        ob.location=o
        if 'Panel' in label:
            # Keep the actual oriented panel dimensions and axes for runtime fracture.
            def vec(v):return [v.x,v.z,-v.y]
            ob['edges']=[q for i in [1,3,4] for q in vec(verts[i]-verts[0])]
            ob['tint']=colors[0]
        if label.startswith("Glow"):
            data.materials.append(mat(lamp))
            continue
        data.materials.append(mat("ffffff"))
        attr=data.color_attributes.new(name="Col",type="BYTE_COLOR",domain="CORNER")
        pal={c:tuple((v/255)**2.2 for v in bytes.fromhex(c))+(1,) for c in set(colors)}
        attr.data.foreach_set("color",[v for col,face in zip(colors,faces) for _ in face for v in pal[col]])
        data.color_attributes.active_color=attr
        data.color_attributes.render_color_index=0
    m=mat("ffffff")
    col=m.node_tree.nodes.new('ShaderNodeVertexColor');col.layer_name='Col'
    m.node_tree.links.new(col.outputs[0],m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'])
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(Path(__file__).with_name(name+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),export_apply=True,export_extras=True,export_format='GLB',export_yup=True,export_vertex_color='MATERIAL')
sides=(-1,1)
stone=['81796e','656563','8d8a80','565655','67676a']
grass=['617234','546929','7c8237','7e893f']
def lump(x,y,z,w,h,d,c,n=6):
    pts=[]
    for j in range(2):
        for i in range(n):
            a=2*pi*(i+.22*j)/n; r=U(.79,1.14)*(.65 if j else 1)
            pts.append((x+cos(a)*r*w,y+h*(j-.3+U(-.17,.17)),z+sin(a)*d*r))
    pts.extend([(x,y+h,z),(x,y-h*.65,z)])
    fs=[]
    for i in range(n):
        k=(i+1)%n
        fs.extend([(i,i+n,k),(k,i+n,k+n),(i+n,2*n,k+n),(k,2*n+1,i)])
    mesh(pts,fs,c)
def tree(x,y,z,h,leaf=False):
    tube((x,y-.35,z),(x+.15,y+.9*h,z),.084*h,'65422c',7,.32)
    for i in range(4):
        a=i*1.57
        tube((x,y+h*.09,z),(x+cos(a)*.11*h,y-.13,z+sin(a)*.11*h),h*.055,'55321f',5,.23)
    if leaf:
        for i in range(5):
            a=i*2.5
            v=(x+h*.155*cos(a),y+h*(.55+i*.084),z+h*.155*sin(a))
            tube((x,y+.32*h,z),v,.03*h,'593729',5,.42)
            lump(*v,.235*h,.25*h,.22*h,pick(['648333','89963c','a1a840','5a782c','506e32']))
    else:
        for i,c in enumerate(['153d36','1c553d','2b6847','458256','619457']):
            tube((x,y+h*(.26+i*.125),z),(x+.17,y+h*(.64+i*.106),z),h*(.53-i*.071),c,8,.014)
def herbs(x,y,z,s):
    for j in range(6):
        a=U(0,6.28);r=U(.01,.22)*s
        X=x+r*sin(a); Z=z+r*cos(a)
        u=.085*s*cos(a);v=.085*s*sin(a)
        mesh([(X-u,y,Z+v),(X+u,y,Z-v),(X+2*r*sin(a),y+U(.16,.54)*s,Z+2*r*cos(a))],[(0,1,2),(2,1,0)],pick(['86953c','99a74d','5c822f','b8a652']))
def litter(x,y,z,s=1):
    r=random.random()
    if r<.19:
        bar((x,y,z),(x+.58*s,y+.07,z+.13*s),.052*s,.052*s,'5e402a')
        bar((x+.27*s,y+.04,z+.06*s),(x+.46*s,y+.1,z-.16*s),.029*s,.029*s,'7a4f35')
    elif r<.40: lump(x,y,z,.22*s,.15*s,.16*s,pick(stone),4)
    elif r<.51:
        for i in range(3): lump(x+U(-.34,.34)*s,y+.24*s,z+U(-.36,.36)*s,.42*s,U(.35,.8)*s,.49*s,pick(['455d23','8a982d','61792a']),5)
    else: herbs(x,y,z,s)
def plankcrate(x,y,z,a=1):
    box(x,y+a*.5,z,a,a,a,'8a5432')
    for s in sides:
        for t in sides:
            box(x+s*.43*a,y+.5*a,z+t*.49*a,.12*a,a,.12*a,end)
            box(x,y+(.5+.43*t)*a,z+s*.5*a,a,.12*a,.1*a,end)
        bar((x-.4*a,y+.1*a,z+s*.54*a),(x+.4*a,y+.9*a,z+s*.54*a),.07*a,.11*a,'e2a76e')
def quad(a,b,c,d,col):mesh([a,b,c,d],[(0,1,2),(0,2,3)],col)
def grid(xs,ss,func,palette):
    for s,t in zip(ss,ss[1:]):
        for x,u in zip(xs,xs[1:]):
            quad(func(x,s),func(u,s),func(u,t),func(x,t),palette((x+u)/2,(s+t)/2))
def mx(s):return min(18,max(0,s-34))*.55
def my(s):return -.245*max(0,min(s,84))
def outside(x,s):return .14*sin(s*.7)*sin(x)+min(1,max(0,(abs(x)-2)/4))*(.8+.6*cos(.4*x)+.85*sin(s*.29+x*.4))
def mine():
    start()
    group("SolidTrail")
    grid(range(-48,49),range(-44,1),lambda x,s:(x,outside(x,s),-s),lambda x,s:pick(['a98854','9f794d','b58d5b']) if abs(x-.72*sin(s*.37))<2.1 else pick(grass))
    group("Forest")
    for i in range(250):
        x=pick(sides)*U(4.4,46);s=U(-43,-1)
        tree(x,outside(x,s)-.35,-s,U(4,14),i%4==0)
    for i in range(1450):
        x=U(-22,22);s=U(-34,-.2)
        litter(x,outside(x,s)-.035,-s,U(.65,1.7) if abs(x)>2.3 else .4)
    group('SolidMountain')
    for sign in sides:
        for i in range(38):
            x=sign*U(8,47); z=U(-17,-5)
            lump(x,5,z,min(abs(x)-3.4,10)*.83,U(7,24),U(6,10),pick(stone),8)
    for i in range(18):
        lump(U(-27,27),24,U(-44,-19),U(11,23),U(16,39),U(9,17),pick(stone),9)
    for i in range(7):
        lump(U(-7,7),12,-7,7,10,9,pick(stone),9)
    group('Portal')
    for sign in sides:
        box(sign*2.95,2,0,.53,5,.82,'754328')
        bar((sign*2.95,2.1,.52),(sign*1.06,4.52,.52),.25,.25,'a77146')
        for h in [.25,.54,3.8,4.3]:box(sign*2.95,h,0,.62,.18,.91,steel)
    box(0,4.38,.1,7.4,.51,1.2,'583828')
    box(0,4.04,.84,3.38,.85,.18,'29373c')
    for i in range(7):plankcrate(-3.85-i%3*1.16,.02+i//3,2,1)
    for i in range(10):
        x=3.45+.22*sin(i)
        box(x,.62,1+i*1.6,.18,1.6,.18,timber)
        if i:bar((x,.91,1+i*1.6),(3.45+.22*sin(i-1),.91,1+(i-1)*1.6),.15,.18,end)
    group('SolidBed')
    def edge(s,q):
        return 3.28+mx(s) if s<=40 else 3.28
    # Open hall at the fork, two independent bores from the dividing pier.
    for sign,lo,hi in [(0,0,40),(-1,40,58),(1,40,110)]:
        def pp(s,x,h=0): return (sign*mx(s)+x,my(s)+h,-s)
        for s in range(lo,hi):
            group('SolidBed')
            u=edge(s,sign) if not sign else 3.28
            v=edge(s+1,sign) if not sign else 3.28
            quad(pp(s,-u),pp(s,u),pp(s+1,v),pp(s+1,-v),pick(['645648','615043','756656']))
            group('SolidTunnel')
            def ring(a,w):
                return [pp(a,x*w,h) for x,h in [(-1,-.25),(-1,2.6),(-.74,4.05),(-.36,4.68),(.36,4.68),(.74,4.05),(1,2.6),(1,-.25)]]
            a,b=ring(s,u),ring(s+1,v)
            for k in range(7):
                quad(b[k],b[k+1],a[k+1],a[k],pick(['423935','483f3c','514742','514742','594d43']))
            if s==hi-1 and sign:box(*pp(hi,0,2.1),7,5,.56,'433931')
            group('Trim')
            for side in sides:
                lump(*pp(s,side*(u-.14),.32),U(.24,.62),U(.42,1.9),U(.68,1.33),pick(stone),5)
                for j in range(3):lump(*pp(s+U(0,.9),side*U(1.05,u),.035),.16,U(.09,.23),.19,pick(stone),4)
                bar(pp(s,side*(u-.76),3.22),pp(s+1,side*(v-.76),3.22),.056,.065,ochre if side==1 else coal)
                if s%5==0:
                    box(*pp(s,side*(u-.68),1.83),.26,4,.34,'8d5939')
                    bar(pp(s,side*(u-.66),2.6),pp(s,side*(u-1.6),3.8),.19,.25,'bd8952')
                    for h in [.34,3.41]:box(*pp(s,side*(u-.68),h),.32,.22,.43,steel)
            if s%5==0:
                box(*pp(s,0,3.86),u*2-.25,.35,.4,'845732')
                tube(pp(s,0,3.74),pp(s,0,3.55),.28,steel,8,2.4)
                group('Glow'+str(sign+1));box(*pp(s,0,3.48),.43,.2,.39,lamp)
    group('Rail')
    for direction,lo,hi in [(1,-7,109),(-1,34,57)]:
        def point(s,x,h): return (direction*mx(s)+x,my(s)+h,-s)
        for s in range(lo,hi):
            for side in sides:
                for h,w,d,c in [(.101,.09,.13,steel),(.18,.125,.043,'afa99a')]:
                    bar(point(s,.72*side,h),point(s+1,.72*side,h),w,d,c)
            for i in [0,.5]:
                box(*point(s+i,0,.027),2.07,.098,.26,pick(['915d3e','543621','795039']))
    group("Junction")
    box(0,my(40)+1.55,-40,.65,3.8,.65,timber)
    box(0,my(40)+2.4,-39.55,3.4,.9,.16,'222d30')
    box(0,my(40)+2.4,-39.44,2.44,.14,.08,ochre)
    for t in sides:bar((-1.27,my(40)+2.4,-39.4),(-.73,my(40)+2.4+t*.37,-39.4),.09,.15,ochre)
    box(0,my(37)+.19,-37,1,.43,.84,steel)
    group("Lever",(0,my(37)+.4,-37))
    tube((0,my(37)+.35,-37),(0,my(37)+1.54,-37),.125,ice)
    lump(0,my(37)+1.55,-37,.25,.23,.23,red)
    group("Materials");plankcrate(11.9,my(78),-78,1.15)
    for i in range(4):
        group('Stock'+str(i))
        box(11.55+i*.225,my(78)+1.34,-78,.17,.34,.47,red)
    for i,s in enumerate([86,92,98,104]):
        sign=(-1)**i; x=9.9+sign*2.62
        # Irregular, interlocking stone cells. Paint lives on the triangles themselves.
        cy=my(s)+1.4
        def vertex(row,col):
            v=col*.47-1.88; h=row*.48-1.44
            d=1.07-.16*abs(v)-.18*abs(h)+.09*sin(8*v+3*h+i)+.09*cos(h*7-v*4)
            return Vector((x-sign*d,cy+h+.044*sin(col*4+row),-s+v+.058*cos(4*col+row)))
        def painted(tri):
            polygons=[tri]
            for slope in [-1,1]:
                for bound in [-.076,.076]:
                    pieces=[]
                    def val(pt):return pt.y-cy+slope*(pt.z+s)-bound
                    for poly in polygons:
                        for k in sides:
                            sub=[]
                            for l,P in enumerate(poly):
                                Q=poly[l-1]
                                if val(P)*val(Q)<0:sub.append(P.lerp(Q,val(P)/(val(P)-val(Q))))
                                if k*val(P)>=0:sub.append(P)
                            if len(sub)>=3:pieces.append(sub)
                    polygons=pieces
            shade=pick(['202127','30333a','222733','35393c','15191c','29282c'])
            for poly in polygons:
                mid=sum(poly,Vector())/len(poly); u=abs(mid.z+s);v=abs(mid.y-cy)
                col=pick(['ffcd12','ffdc2d','efb914']) if abs(u-v)<.077 and max(u,v)<.64 else shade
                mesh(poly,[list(range(len(poly)))],col)
        for row in range(6):
            for col in range(8):
                A,B,C,D=vertex(row,col),vertex(row,col+1),vertex(row+1,col+1),vertex(row+1,col)
                if sign<0:B,D=D,B
                front=[A,B,C,D]
                group("Shard%d_%d_%d"%(i,row,col),sum(front,Vector())*.25+Vector((.22*sign,0,0)))
                painted([A,B,C]);painted([A,C,D])
                back=[Vector((x+.41*sign,t.y,t.z)) for t in front]
                mesh(front+back,[(7,6,5,4)]+[(k,(k+4),(k+1)%4+4,(k+1)%4) for k in range(4)],pick(['2d3135','3a393b','1d1c20']))
        group("Seam%d"%i,(x,cy,-s))
        for j in range(16):
            lump(x+sign*.44,my(s)+U(.1,2.6),-s+U(-1.6,1.6),.48,.67,.67,pick(stone),6)
        center=vertex(3,4)
        group('Chip'+str(i),center)
        box(center.x-sign*.12,cy,-s,.29,.45,.32,red)
        box(center.x-sign*.12,cy,-s,.32,.13,.34,ice)
    finish('mine')
    start();group('Cart')
    box(0,.59,0,1.62,.21,2.1,steel)
    for sign in sides:
        box(.74*sign,1.04,0,.14,.9,2.17,'63757a')
        box(0,1.04,sign*1.02,1.46,.92,.13,'455558')
        for j in sides:
            tube((.55*sign,.38,j*.7),(.86*sign,.38,j*.7),.49,coal,16)
            tube((.86*sign,.38,j*.7),(.91*sign,.38,j*.7),.25,steel)
            box(.82*sign,1.,j*.94,.08,.91,.14,ochre)
        box(0,1.48,sign*1.04,1.71,.12,.17,ochre)
        box(sign*.74,1.48,0,.17,.12,2.12,ochre)
    finish('cart')
    start();group('Coal');lump(0,0,0,.38,.35,.39,'222733',8);lump(-.16,.09,.11,.24,.31,.26,'393e49');finish('coal')
    start();group('Lighter');box(0,0,0,.087,.134,.034,ochre);box(0,.084,0,.076,.042,.032,steel);finish('lighter')
if "mine" in sys.argv: mine()
def field():
    start()
    def height(x,s):return .08*sin(x*.5+s*.3)+min(1,(s-2)/18)*(.42*sin(s*.2)+.55*cos(x*.21+s*.16)) if s>=2 else .2*sin(x*.22)
    group('SolidField')
    grid(range(-110,111,2),range(2,157,2),lambda x,s:(x,height(x,s),-s),lambda x,s:pick(['7b723d','827944','8a824c','85783e','856b46']))
    grid(range(-110,111,2),range(-44,-1,2),lambda x,s:(x,height(x,s),-s),lambda x,s:pick(grass))
    box(0,-1.69,0,50,1,4,'5e4d36')
    for s in sides:
        box(0,-.7,s*2.12,225,1.44,.45,'664b37')
        box(24*s,-.6,0,1.6,1.6,5,'5d4631')
        box(65*s,-.5,0,81,1,5,'7d7139')
    group('Dugout')
    for j in range(-24,24):
        for k in range(5):box(j+.5,-1.16,(k-2)*.73,.95,U(.075,.12),.7,pick(['78533a','654529','765639']))
        for side in sides:
            for i in range(5):box(j+.5,-1.05+i*.24,1.89*side,.99,.22,.11,pick(['78533a','654529','89623b']))
            if not j%2:box(j,-.57,1.74*side,.17,1.64,.21,'463529')
            for k in range(2 if j%7 in (2,3,4) else 1):
                lump(j+.5,k*.31+.09,2.1*side,.69,.27,.39,pick(['bca372','9f8257','80714a']),7)
    for i in range(9):plankcrate(15+i%3*1.1,-1.14+i//3*.77,1.08,.77)
    for y in [-.87,-.18]:box(-8,y,-1.37,3,.12,.79,'a36a39')
    for s in sides:box(-8+s*1.43,-.14,-1.36,.16,2,.75,timber)
    group('Field')
    for i in range(3000):
        s=U(3,110);x=U(-84,84)
        litter(x,height(x,s)-.14,-s,U(.83,2.14))
    for i in range(178):
        x=pick(sides)*U(48,96);s=U(3,136)
        if i%2==0:x=U(-80,80);s=U(100,136)
        tree(x,height(x,s)-.3,-s,U(6,16),i%3)
    for i in range(72):
        x=U(-64,64);s=U(12,104);y=height(x,s)
        if i%3==0:
            tube((x,y-.62,-s),(x+.65,y+U(2.4,6),-s),.68,'41332c',6,.35)
            bar((x+.28,y+1.6,-s),(x-1.42,y+3.46,-s),.25,.25,'4b3b32')
        else:
            for sign in sides:bar((x+sign,y-.23,-s),(x-sign,y+1.5,-s),.25,.24,steel)
            bar((x,y-.15,-s+1.03),(x,y+1.5,-s-1.03),.2,.22,steel)
    for i in range(30):
        x=U(-76,76);s=U(6,90); y=height(x,s)
        tube((x,y-.18,-s),(x,y+.14,-s),U(3.2,6),'493c30',10,1.32)
        for j in range(12):lump(x+cos(j*.52)*2,y+.13,-s+sin(j*.52)*2,.69,.35,.64,'594436',5)
    for sign in sides:
        for i in range(24):lump(sign*U(42,120),1,U(-135,-76),17,U(12,36),24,pick(stone),8)
    group('Pickup',(-8,.12,-1.34))
    tube((-9,.14,-1.34),(-7,.14,-1.34),.34,'678565')
    for j in [-9,-7.2,-7.8]:tube((j,.14,-1.34),(j+.14,.14,-1.34),.43,ochre)
    group('Mount',(8,.3,-1.32))
    tube((8,-1.1,-1.32),(8,.25,-1.32),.25,steel)
    box(8,.32,-1.4,.51,.51,.76,coal)
    for sign in sides:
        box(8+sign*.41,.36,-1.36,.31,.51,.91,'526354')
        tube((8+sign*.21,.48,-1.32),(8+sign*.21,.65,-3.3),.15,steel)
    finish('field')
def vehicle(ally):
    global panels
    start();panels=True
    c,lo,hi,dirt=('586c4a','374535','81906a','67624d') if ally else ('9e8760','554f41','bea678','786342')
    rubber='292b29'; rim='555551'
    group('Hull')
    box(0,.64,0,2.61,.26,5.1,lo)
    for i in range(5):
        box(0,1.08,-2.16+1.08*i,2.79,.76,1.075,lo)
    for side in sides:
        x=side*1.67
        # articulated tread belt following two ramps and circular end caps
        points=[(-2.31,.115),(2.31,.115),(3.1,.64),(3.16,1.),(2.94,1.32),(-2.94,1.32),(-3.16,1.),(-3.1,.64)]
        panels=False
        for j,(z,y) in enumerate(points):
            zz,yy=points[(j+1)%len(points)]
            n=max(1,round(math.hypot(zz-z,yy-y)/.217))
            for k in range(n):
                def pt(d,u=0):return (x+u,y+(yy-y)*d/n,z+(zz-z)*d/n)
                if k%4==0:group("Track%d_%d_%d"%(1+side,j,k),pt(k))
                bar(pt(k),pt(k+.965),.74,.146,pick([rubber,'393835','47443e']))
                bar(pt(k+.28),pt(k+.59),.795,.19,rim)
                tube(pt(k,.37*side),pt(k,.42*side),.085,dirt,6)
        for k in range(7 if ally else 10):
            endcap=k==0 or k==(6 if ally else 9)
            z=(-2.76 if k==0 else 2.76) if endcap else (-2.05+(k-1)*1.025 if ally else -2.05+(k-1)*.59)
            y=.865 if endcap else .65
            r=.41 if endcap else (.51 if ally else .535)
            group('Roll%d_%d'%(1+side,k),(x,y,z))
            shift=.125 if not ally and k%2==1 else 0
            def cylinder(a,b,d,col):tube((x+side*(a+shift),y,z),(x+side*(b+shift),y,z),d,col,20)
            cylinder(-.27,.20,2*r,rubber)
            cylinder(.20,.246,1.74*r,c)
            cylinder(.246,.26,1.44*r,lo)
            cylinder(.26,.31,r*.91,hi if endcap else c)
            cylinder(.31,.36,r*.49,lo)
            for j in range(8):
                a=j*pi*.25
                yy=y+sin(a)*.56*r;zz=z+cos(a)*.56*r
                tube((x+side*(shift+.25),yy,zz),(x+side*(shift+.28),yy,zz),.083,coal,6)
        panels=True
        for j in range(6):
            z=-2.56+j*1.025
            group("Skirt%d_%d"%(1+side,j))
            box(x,1.465,z,.94,.102,1.02,hi)
            box(x+side*.417,1.37,z,.06,.22,1.015,pick([lo,c,dirt]))
            if not ally and j%2==0:box(x,1.616,z,.61,.215,.92,c)
        if ally:
            group("Case%d"%(side+1),(x,1.7,1.9))
            tube((x,1.71,1.),(x,1.71,2.91),.49,lo,16)
            for z in [1.25,2.6]:tube((x,1.71,z),(x,1.71,z+.062),.51,hi)
        group("Hull")
        bar((1.61*side,1.45,-.03),((1.31 if ally else 1.57)*side,2.,-.03),5.14,.18,c)
        group("Light%d"%(side+1),(x*.78,1.64,-2.8))
        tube((x*.78,1.64,-2.52),(x*.78,1.64,-2.96),.273,lo,16)
        tube((x*.78,1.64,-2.96),(x*.78,1.64,-2.99),.205,'fff2b0',16)
        for k in range(3):
            bar((x*.78-.15,1.55+.079*k,-3),(x*.78+.15,1.55+.079*k,-3),.015,.018,steel)
    group('Hull')
    for s in sides:
        bar((0,1.34,3.01*s),(0,1.95,(2.27 if ally else 2.63)*s),3.12,.22,c)
    box(0,1.91,0,2.79 if ally else 3.13,.19,4.87,c)
    panels=False
    group('Vent',(0,2.,2.15))
    for j in range(12):box(0,2.024,1.59+.079*j,2.26,.056,.04,lo)
    group('Bearing',(0,2.,-.23))
    tube((0,1.96,-.23),(0,2.18,-.23),2.72,lo,28)
    # Curved cast shell and chamfered plate shell, modelled in separate sectors.
    count=20 if ally else 12
    rings=[(2.11,1.19,1.26),(2.32,1.49,1.55),(2.78,1.32,1.34),(3.02,1.02,1.04)] if ally else [(2.1,1.45,1.58),(2.21,1.55,1.69),(3.,1.53,1.62),(3.09,1.43,1.55)]
    def point(j,k,inner=1):
        a=(j+.5)*2*pi/count
        h,w,d=rings[k]
        power=.86 if ally else .46
        def v(x):return math.copysign(abs(x)**power,x)
        return (inner*w*v(cos(a)),h,-.26+inner*d*v(sin(a)))
    for j in range(count):
        group('Crown%02d'%j,point(j,1))
        for k in range(3):
            verts=[point(u,t,i) for i in [1,.81] for t in (k,k+1) for u in (j,j+1)]
            mesh(verts,[(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)],hi if k==2 else pick([c,c,c,dirt]))
        a,b=point(j,3),point(j+1,3)
        mesh([a,b,(0,a[1],-.26)],[(0,2,1)],c)
        if j%2==0:
            x,y,z=point(j,2,1.025)
            lump(x,y,z,.055,.055,.055,'a7a48a',5)
    group("Hatch",(.36,3.18,.12))
    tube((.36,3,.12),(.36,3.34,.12),.89,lo,20)
    tube((.36,3.34,.12),(.36,3.43,.12),.96,c,20)
    for i in range(8):box(.36+.406*sin(i*pi/4),3.21,.12+.406*cos(i*pi/4),.15,.095,.15,coal)
    group("Mounting",(0,2.53,-1.69))
    lump(0,2.51,-1.67,.84,.573,.58,lo,12)
    for j in range(7):
        z=-1.85-j*.59
        group("Nose%d"%j,(0,2.55,z-.3))
        tube((0,2.55,z),(0,2.55,z-.594),.328 if j<2 else .214,c,16)
        if j in [0,2,6]:tube((0,2.55,z),(0,2.55,z-.12),.38 if j==0 else .284,lo,16)
    tube((0,2.55,z-.594),(0,2.55,z-.6),.155,coal,14)
    finish('cedar' if ally else 'bison')
def air():
    global panels
    start();panels=True
    for i in range(13):
        z=-2.1+i*.55
        group("Body%d"%i,(0,.017*i,z+.275))
        tube((0,.017*i,z),(0,.017*(i+1),z+.55),1.74-.097*i,'506355' if i%4 else '66735a',16,(1.74-.097*(i+1))/(1.74-.097*i))
    group("Glass",(0,1,0))
    lump(0,.66,.03,.71,.99,1.52,'75959d',9)
    for z in [-.58,.51]:box(0,1.23,z,1.12,.1,.1,steel)
    for j in range(4):
        z=-2.05-.36*j;group('Motor%d'%j,(0,0,z))
        for k in range(12):
            a=k*pi/6
            group("Motor%dS%d"%(j,k),(.72*cos(a),.72*sin(a),z))
            tube((.67*cos(a),.67*sin(a),z+.19),(.67*cos(a),.67*sin(a),z-.19),.43,ochre if j%2 else '51594d',6,.98)
        group("Core%d"%j,(0,0,z))
        tube((0,0,z+.19),(0,0,z-.19),1.01,steel,12)
    group('Rotor',(0,0,-3.4))
    for a in range(3):
        bar((0,0,-3.46),(1.72*cos(2*pi*a/3),1.72*sin(2*pi*a/3),-3.46),.23,.1,coal)
    tube((0,0,-3.45),(0,0,-3.99),.66,ochre,10,.07)
    for side in sides:
        for j in range(7):
            x=(1+j*.94)*side;z=-.61+j*.154
            group(('Left' if side<0 else 'Right')+str(j),(x,0,z))
            box(x,-.06,z,.955,.29,3.27-j*.31,'67765b' if j!=5 else ochre)
            box(x,-.04,z-1.58+j*.15,.955,.3,.13,steel)
        group("Tail"+str(side+1),(side,0,4))
        box(1.33*side,.2,4.35,2.4,.23,1.18,'55624a')
    group('Fin',(0,1,4.46));bar((0,.15,4.28),(0,1.92,4.94),1.62,.2,'667453',0,.52)
    finish('swift')
    start();group("Handheld")
    tube((0,0,.26),(0,.01,-.65),.14,'4f6249')
    for z in [-.48,-.02,.15]:tube((0,0,z),(0,0,z-.06),.168,steel)
    box(0,.082,-.15,.038,.06,.12,ochre)
    finish('handheld')
    start();group("Streak");box(0,0,0,.065,.065,1,'ffcb4e');finish('streak')
if "field" in sys.argv:field();vehicle(True);vehicle(False);air()
def monster():
    global panels
    for idx,paint in enumerate(['ed5a19','18a7ac','c2ce25']):
        start()
        panels=True
        group('Chassis')
        box(0,.93,0,1.58,.44,4.5,'1c2930')
        for side in sides:
            for t in sides:
                bar((.65*side,1.21,.69*t),(1.4*side,.77,1.69*t),.15,.15,ochre)
            tube((side*1.12,1.27,-1.23),(side*1.12,1.27,1.23),.13,steel)
        group('Cabin')
        # The cab is hollow, with a bed, separate skin, seats and cage.
        box(0,1.33,0,2.32,.2,5.23,'38414b')
        for side in sides:
            for j in range(5):box(1.13*side,1.58,-2.08+j*1.04,.16,.53,1.035,paint)
            box(0,1.58,2.53*side,2.28,.6,.16,paint)
            box(side*.58,1.78,.42,.64,.83,.31,coal)
            bar((.96*side,1.46,2.21),(-.96*side,2.52,1.04),.12,.12,steel)
        for j in range(4):box(.60*j-.9,1.87,-1.92,.6,.13,1.39,paint)
        for j in range(3):box(0,1.52+j*.104,-1.97,1.45,.1,1.11,steel if j!=1 else coal)
        group('Glass')
        for side in sides:
            box(0,2.18,-.21+1.123*side,2.39,.76,.047,'44616d')
            box(1.16*side,2.18,-.21,.045,.76,2.24,'324f5a')
        group('Roof')
        box(0,2.63,-.21,2.54,.18,2.52,paint)
        for side in sides:
            box(side*1.185,2.19,-.17,.155,.8,.165,paint)
            for t in sides:box(side*1.18,2.19,-.22+t*1.1,.135,.78,.14,paint)
            bar((side*1.06,2.66,.92),(side*1.06,1.92,2.4),.15,.15,steel)
            box(side*.69,1.94,-2,.21,.066,1.31,ice)
            box(side*.69,2.74,-.21,.21,.055,2.53,ice)
        group("Rack",(0,2.92,-1.2));box(0,2.88,-1.2,2.1,.2,.26,steel)
        for i in range(6):box(-.87+i*.35,2.89,-1.36,.27,.15,.12,ice)
        for s in sides:
            group('Guard'+str(1+s),(0,1.26,s*2.7))
            box(0,1.28,s*2.68,2.67,.31,.34,steel)
            box(0,1.67,s*2.61,1.6,.37,.09,coal)
            for k in range(7):box((k-3)*.204,1.63,s*2.68,.083,.32,.045,steel)
            group('Door'+str(1+s),(1.23*s,1.68,0))
            box(1.23*s,1.68,-.18,.1,.76,2.13,paint)
            box(1.29*s,1.69,-.21,.046,.16,2.11,ice)
            box(1.45*s,2.32,-1.16,.36,.25,.23,coal)
            for t in sides:
                group('Wing%d%d'%(1+s,1+t),(1.41*s,1.83,t*1.72))
                box(1.43*s,1.85,t*1.72,.69,.19,1.78,paint)
                box(1.6*s,1.74,t*1.72,.42,.12,1.66,coal)
                box(1.04*s,1.71,t*2.64,.32,.23,.15,red if t>0 else ice)
                group('Tire%d%d'%(1+s,1+t),(1.45*s,.81,t*1.65))
                z=t*1.65
                tube((.98*s,.81,z),(1.91*s,.81,z),1.51,'172027',20)
                for k in range(16):
                    a=k*pi/8
                    bar((1*s,.81+.75*sin(a),z+.75*cos(a)),(1.9*s,.81+.75*sin(a+.19),z+.75*cos(a+.19)),.204,.144,'30363a')
                for r,b,c in [(.99,1.94,paint),(.76,1.96,steel),(.44,1.99,coal),(.21,2.01,ochre)]:
                    tube((1.89*s,.81,z),(b*s,.81,z),r,c,16)
        finish('truck%d'%idx)
def rx(s):return 27*sin(s*.015)-14*sin(s*.029)+3.6*(1-cos(s*.049))
def ry(s,d=0):return 4*sin(s*.022)+2.3*sin(s*.041)+.18*sin(s*.32)+.078*sin(s*.63+d*.58)+.09*sin(d*1.17+s*.19)+min(1,max(0,(abs(d)-18)/16))*(3+2.6*cos(s*.129+d*.29))
def bypass(s):
    k=(s-220)%475
    return (16*sin(pi*k/144)**2*(1 if ((s-220)//475)%2 else -1)) if k<144 else 0
def race():
    monster()
    start()
    for i in range(2):
        group('Tree%d'%i);tree(0,0,0,9,i==1)
    group('Bush')
    for i in range(6):lump(U(-.75,.75),.36,U(-.59,.59),.74,U(.45,1.1),.66,pick(['405b2e','96a640','668a35']),5)
    group('Grass')
    for i in range(8):herbs(U(-.75,.75),0,U(-.6,.6),U(.75,1.66))
    group('Rock');lump(0,.41,0,1.34,1.64,1.42,'757677',8);lump(.5,.2,.42,.89,.54,.67,'968e7d')
    group('Twigs')
    for j in range(10):litter(U(-1,1),.026,U(-1,1),.56)
    group('Root')
    for i in range(4):tube((0,.63,0),(1.5*sin(1.56*i),.08,1.5*cos(1.56*i)),.52,'654027',6,.37)
    tube((0,-.11,0),(0,1.21,0),1.12,'76482c',8,.69)
    group('Box');plankcrate(0,0,0,1.58)
    group('Fence')
    for z in [-1,1]:box(0,.63,z,.21,1.94,.26,'75512d')
    for y in [.65,1.34]:box(0,y,0,.17,.22,2.69,'bf8e57')
    group('Arch')
    tube((0,.02,0),(0,5.06,0),.89,'633f28',8,.73)
    tube((0,3.8,0),(14,5.91,0),1.16,'745138',10,.38)
    for i in range(6):
        tube((i*2,3.8+i*.3,0),(i*2+2,6+i*.36,.8),.24,'57371e',6,.18)
        if i>2:lump(i*2,6+i*.4,.66,2.6,1.48,1.4,'487330')
    group('Post')
    box(0,.99,0,.19,2,.19,'fbebcb')
    box(0,1.64,0,.21,.36,.21,red)
    group('Hill');lump(0,0,0,25,26,23,'556744',8)
    finish('verge')
    prototypes={ob.name:ob for ob in bpy.context.scene.objects}
    for ob in prototypes.values():ob.use_fake_user=True
    # Prepare fully dressed Blender scene, with linked instances for vegetation.
    bpy.ops.wm.save_as_mainfile(filepath=str(Path(__file__).with_name('verge.blend')),compress=True)
    start()
    props=[]
    def add(kind,s,d,r=0,k=1,hit=0):
        props.append([kind,*[round(x,3) for x in (rx(s)+d,ry(s,d),-s,r,k,hit)]])
    for n in range(-1,30):
        group('Road%02d'%(n+1),(rx(n*100),0,-n*100))
        def surface(d,s):
            if abs(d-bypass(s))<4.2 or abs(d)<7.1:
                return pick(['916741','9d764d','af885c','997150']) if abs(d) not in [2.5,5.5] else '805735'
            return pick(grass)
        grid([-112,-60,-34,-26,-22]+list(range(-21,22))+[22,26,34,60,112],range(n*100,n*100+101,2),lambda d,s:(rx(s)+d,ry(s,d),-s),surface)
    for s in range(-36,2951,2):
        for side in sides:
            bx=bypass(s)
            for j in range(2):
                d=side*U(8.7,53)
                if abs(d-bx)<5.4:continue
                add(pick(['Tree0','Tree0','Tree1']),s+U(-1,1),d,U(0,6),U(.56,1.62),.56 if abs(d)<24 else 0)
            for j in range(3):
                d=side*U(7.6,21)
                if abs(d-bx)<4.65:continue
                add(pick(['Bush','Grass','Twigs','Grass','Bush']),s,d,U(0,6),U(.84,1.7))
            if s%10==0:add('Hill',s,side*U(58,90),U(0,6),U(.8,2))
            if s%22==0 and abs(side*7.5-bx)>4:add('Post',s,side*7.5)
            if s%6==0:add('Twigs',s,side*U(1,7),U(0,6))
    for j,s in enumerate(range(56,2835,32)):
        if any(abs(s-l)<23 for l in range(140,2800,315)):continue
        side=(-1)**j
        if j%6==0:add('Arch',s,-6,0,1,.75)
        elif j%5==1:
            for u in range(5):add('Fence',s+u*2,side*(6-u*.46),.22*side,1,1.12)
        else:
            kind=pick(['Root','Box','Rock','Tree0','Rock','Tree1'])
            add(kind,s,side*(U(2.85,5.4) if not bypass(s) else U(.3,3.4)),U(0,6),U(.89,1.12),{'Root':1.16,'Box':1.06,'Rock':1.44}.get(kind,.73))
    for i,s in enumerate(range(140,2800,315)):
        group('Barn%02d'%i,(rx(s),ry(s),-s))
        for t in range(s-10,s+10,2):
            def v(a,d,h):return (rx(a)+d,ry(a)+h,-a)
            for side in sides:
                for j in range(4):
                    a=t+j*.5
                    bar(v(a,side*6.8,-.52),v(a,side*6.8,5.7),.32,.56,pick(['964022','b84e2a','863625'] if i%2 else ['81512e','95663c','714831']))
                for y in [.52,4.87]:bar(v(t,side*6.55,y),v(t+2,side*6.55,y),.25,.25,'d7b283')
                quad(v(t,0,8.31),v(t,side*7.54,5.26),v(t+2,side*7.54,5.26),v(t+2,0,8.31),'425158')
                quad(v(t+2,0,8.31),v(t+2,side*7.54,5.26),v(t,side*7.54,5.26),v(t,0,8.31),'334047')
                if t%2==s%2:
                    bar(v(t,side*6.56,-.44),v(t,side*6.56,5.68),.34,.38,'51311d')
                if t==s-10 or t==s+8:
                    bar(v(t,side*6.97,5.14),v(t,0,8.24),.32,.41,ice)
                    bar(v(t,-6.8,5.1),v(t,6.8,5.1),.31,.38,ice)
            if t==s:add('Box',t,4.55,0,1,1)
    for s in [0,2850]:
        group('Gate%d'%s,(rx(s),ry(s),-s))
        for side in sides:
            box(rx(s)+side*8,ry(s)+3,-s,.52,8,.52,red)
        for j in range(32):
            for h in range(3):
                box(rx(s)-7.75+j*.5,ry(s)+5.65+h*.5,-s,.51,.51,.27,ice if (h+j)%2 else coal)
    (out/'verge.json').write_text(json.dumps(props,separators=(',',':')))
    finish('valley')
    with bpy.data.libraries.load(str(Path(__file__).with_name('verge.blend'))) as (src,dst):
        dst.meshes=src.meshes
    geo={m.name:m for m in dst.meshes}
    for k,x,y,z,r,scale,hit in props:
        ob=bpy.data.objects.new(k,geo[k]);bpy.context.collection.objects.link(ob)
        ob.location=xyz((x,y,z));ob.rotation_euler.z=r;ob.scale=(scale,)*3
    bpy.ops.wm.save_as_mainfile(filepath=str(Path(__file__).with_name('valley.blend')),compress=True)
if "race" in sys.argv:race()
elif "trucks" in sys.argv:monster()
if "field" in sys.argv or "comet" in sys.argv:
    start();group("Comet")
    tube((0,0,.45),(0,0,-.4),.23,steel,10)
    tube((0,0,-.4),(0,0,-.65),.23,ochre,10,.08)
    tube((0,0,.45),(0,0,1.05),.22,'ffc241',10,.04)
    finish("comet")
