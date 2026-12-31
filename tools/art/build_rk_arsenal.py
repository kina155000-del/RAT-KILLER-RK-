"""Original RK game-prop exterior meshes. All measurements arbitrary game units.
No real reference, functional construction, mechanisms, internal assemblies, or fabrication data.
Blender coordinates are transformed from game-style XYZ (Y up, front -Z).
Run: blender -b --python tools/art/build_rk_arsenal.py -- <output directory>
"""
import bpy, math, os, sys, json
from pathlib import Path
from mathutils import Vector, Matrix
OUT=Path(sys.argv[sys.argv.index("--")+1] if "--" in sys.argv else "assets/arsenal")
OUT.mkdir(parents=True,exist_ok=True)
BUDGET=10000
# Stylized display lengths in arbitrary relative game units, chosen to fit existing camera.
TARGET_LENGTH={"broom":1.50,"bat":0.95,"pistol":0.60,"hammer":0.80,"shotgun":1.50,"carbine":1.10,"precision":1.55,"pulse_launcher":1.15}
PALETTE={
 "graphite":("#35414a",.45,.36),
 "slate":("#647685",.44,.46),
 "black":("#181f24",.31,.55),
 "rubber":("#20292d",.04,.8),
 "yellow":("#e8b43b",.21,.38),
 "orange":("#d87332",.18,.45),
 "wood":("#9a673f",.02,.65),
 "wood_light":("#c39256",.02,.71),
 "bristle":("#d3ad60",.0,.9),
 "bronze":("#97714a",.32,.44),
 "steel":("#a0aab0",.55,.35),
 "cyan":("#56d4dd",.22,.32),
 "teal":("#284e56",.25,.52),
}
MAT={}
def linear(h):
    s=[int(h[i:i+2],16)/255 for i in (1,3,5)]
    return tuple(v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in s)+(1,)
def material(name):
    if name in MAT:return MAT[name]
    h,metal,rough=PALETTE[name]
    m=bpy.data.materials.new("RK_"+name);m.diffuse_color=linear(h);m.use_nodes=True
    node=m.node_tree.nodes.get("Principled BSDF")
    node.inputs["Base Color"].default_value=linear(h)
    node.inputs["Metallic"].default_value=metal;node.inputs["Roughness"].default_value=rough
    if name=="cyan":
        node.inputs["Emission Color"].default_value=linear(h);node.inputs["Emission Strength"].default_value=.32
    MAT[name]=m;return m
def g(p):return Vector((p[0],-p[2],p[1]))
def setmat(o,m):o.data.materials.append(material(m));return o
def finish(o,bev=0.0):
    if bev>0:
        b=o.modifiers.new("Soft stylized exterior corners","BEVEL");b.width=bev;b.segments=2;b.limit_method="ANGLE";b.angle_limit=.45
        b.harden_normals=True
    w=o.modifiers.new("Weighted exterior normals","WEIGHTED_NORMAL");w.keep_sharp=True
    return o
def box(n,p,d,m,bevel=.012,tilt=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=g(p));o=bpy.context.object;o.name=n
    o.scale=(d[0],d[2],d[1]);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if tilt:o.rotation_euler[0]=tilt
    return finish(setmat(o,m),min(bevel,min(d)*.35))
def mesh(n,verts,faces,m,smooth=False,bevel=0.0):
    data=bpy.data.meshes.new(n);data.from_pydata([g(v) for v in verts],[],faces);data.update()
    o=bpy.data.objects.new(n,data);bpy.context.collection.objects.link(o);setmat(o,m)
    if smooth:
        for f in data.polygons:f.use_smooth=True
    if bevel:return finish(o,bevel)
    return o
def prism(n,points,width,m,x=0.0,bevel=.009):
    # Exterior graphic shell, side silhouette in visual Z/Y plane.
    L=len(points);v=[(x-width/2,y,z) for z,y in points]+[(x+width/2,y,z) for z,y in points]
    f=[tuple(range(L-1,-1,-1)),tuple(range(L,2*L))]
    f += [(i,(i+1)%L,(i+1)%L+L,i+L) for i in range(L)]
    return mesh(n,v,f,m,False,bevel)
def rod(n,a,b,r,m,segments=12,r2=None):
    A,B=g(a),g(b);D=B-A
    bpy.ops.mesh.primitive_cone_add(vertices=segments,radius1=r,radius2=r if r2 is None else r2,depth=D.length,location=(A+B)*.5)
    o=bpy.context.object;o.name=n;o.rotation_euler=D.to_track_quat("Z","Y").to_euler()
    for f in o.data.polygons:
        if len(f.vertices)==4:f.use_smooth=True
    return setmat(o,m)
def lathe(n,profile,m,seg=16,center=(0,0)):
    # Decorative solid turned tool exterior (never a bore or mechanism).
    verts=[]
    for z,r in profile:
        for k in range(seg):
            a=k*math.tau/seg;verts.append((center[0]+r*math.cos(a),center[1]+r*math.sin(a),z))
    faces=[tuple(range(seg-1,-1,-1)),tuple(range((len(profile)-1)*seg,len(profile)*seg))]
    for j in range(len(profile)-1):
        for i in range(seg):
            a=j*seg+i;b=j*seg+(i+1)%seg;faces.append((a,b,b+seg,a+seg))
    return mesh(n,verts,faces,m,True)
def panel(n,points,x,m,depth=.016):
    return prism(n,points,depth,m,x,bevel=.004)
def badge(z,y,x,sign=1):
    # Tiny graphical RK badge; industrial ID panel, no lettering/font dependency.
    side=x*sign
    box("RK badge plate",(side,y,z),(.012,.047,.095),"black",.006)
    # three amber marks + diagonal slash, deliberately decorative
    for dz,dy in [(-.026,.010),(-.026,-.010),(.012,.010)]:
        box("RK stencil",(side+sign*.008,y+dy,z+dz),(.006,.01,.018),"yellow",.002)
    box("RK stencil slash",(side+sign*.008,y,z+.031),(.006,.038,.012),"yellow",.002,tilt=.34)
def fastener(z,y,x):
    for sign in (-1,1):
        rod("Decorative cap",(sign*x,y,z),(sign*(x+.008),y,z),.011,"slate",8)
def rings(zs,r,m,center=(0,0)):
    for z in zs:lathe("Exterior collar",[(z-.012,r),(z-.009,r+.003),(z+.008,r+.003),(z+.012,r)],m,12,center)
def cheek_pair(name,points,width,m):
    for side in (-1,1):panel(name,points,side*width,m)
def grip_shell(z=0.0,y=0.0,width=.145,orange=False):
    # Solid cartoon handgrip silhouette, not functional components.
    pts=[(z+.055,y+.13),(z-.10,y+.115),(z-.105,y+.025),(z-.052,y-.12),(z+.073,y-.14),(z+.105,y-.11),(z+.078,y+.035)]
    prism("Rubber hand grip",pts,width,"rubber",bevel=.018)
    cheek_pair("Grip comfort inlay",[(z+.052,y+.07),(z-.055,y+.058),(z-.051,y-.091),(z+.066,y-.093)],width*.51,"black")
    for side in (-1,1):
        for i in range(4):box("Grip molded texture",(side*(width*.52+.007),y-.05+i*.030,z+.015),(.010,.010,.073),"graphite",.003,tilt=.17)
    box("Grip base accent",(0,y-.137,z+.01),(width*.96,.025,.132),"orange" if orange else "yellow",.008)
def shell_detail(z,y,x):
    for sign in (-1,1):
        badge(z,y,x,sign)
        fastener(z-.11,y+.025,x-.002)
def stock_back(z=.23,y=.08):
    prism("Solid shoulder rest",[(z-.08,y+.07),(z+.17,y+.04),(z+.44,y-.04),(z+.47,y-.12),(z+.43,y-.17),(z+.24,y-.10),(z+.10,y-.025)],.17,"graphite",bevel=.019)
    cheek_pair("Shoulder panel",[(z+.10,y+.025),(z+.39,y-.065),(z+.39,y-.12),(z+.16,y-.059)],.09,"teal")
    box("Soft end cap",(0,y-.083,z+.455),(.195,.17,.028),"rubber",.014)
def closed_tip(z,center_y,r,mat="steel"):
    # Opaque solid decorative cap, no opening / operational detail.
    rod("Solid decorative front cap",(0,center_y,z+.035),(0,center_y,z),r,mat,12,r*.92)
def side_marks(zlist,y,x,m="yellow"):
    for sign in (-1,1):
        for z in zlist:box("Exterior color mark",(sign*x,y,z),(.010,.033,.018),m,.003,tilt=.29)
def broom():
    lathe("Tapered ash handle",[(-1.14,.035),(-.75,.029),(-.30,.029),(.25,.031),(.29,.029),(.31,.020)],"wood",14)
    lathe("Rubber handle",[(-.22,.038),(-.20,.046),(.075,.046),(.105,.04)],"rubber",14)
    rings([-.19,-.12,-.05,.02,.08],.045,"graphite")
    lathe("Safety tail cap",[(.29,.033),(.33,.039),(.35,.027)],"yellow",12)
    lathe("Head collar",[(-1.20,.057),(-1.10,.051),(-1.05,.043)],"graphite",12)
    box("Broom head frame",(0,-.025,-1.22),(.41,.105,.19),"orange",.024)
    box("Broom top inset",(0,.027,-1.22),(.35,.035,.145),"yellow",.015)
    # Individual stylized bristle ribbons, tapered/angled and alternating tone.
    for i in range(16):
        x=(i-7.5)*.025
        box("Bristle bunch",(x,-.12-0.008*(i%3),-1.22),(.027,.18,.17+0.01*(i%2)),"bristle" if i%3 else "wood_light",.006,tilt=.09*(i%3-1))
    for i in [-4,-2,0,2,4]:box("Sweeper rib",(i*.04,.034,-1.23),(.014,.028,.13),"graphite",.004)
    return (0,0,-.58)
def bat():
    lathe("Turned bat silhouette",[(-1.12,.07),(-1.10,.104),(-1.03,.13),(-.69,.126),(-.56,.103),(-.33,.061),(-.15,.044),(.14,.040),(.20,.061),(.23,.043)],"wood",18)
    lathe("Soft grip",[(-.20,.047),(-.16,.052),(.12,.052),(.15,.046)],"rubber",14)
    for i in range(7):rings([-.13+i*.041],.051,"graphite")
    rings([-.63,-.57],.12,"yellow")
    rings([-.97],.13,"bronze")
    lathe("Rounded safety cap",[(-1.15,.038),(-1.14,.072),(-1.12,.073)],"black",14)
    cheek_pair("RK emblem",[(-.83,.053),(-.73,.051),(-.73,.017),(-.83,.012)],.123,"orange")
    return (0,0,-.22)
def hammer():
    lathe("Heavy tool shaft",[(-.82,.045),(-.58,.04),(-.19,.039),(.17,.04),(.21,.055)],"steel",12)
    lathe("Impact tool grip",[(-.20,.044),(-.17,.054),(.17,.054),(.20,.044)],"rubber",14)
    rings([-.14,-.08,-.02,.04,.10,.16],.054,"graphite")
    rings([-.31,-.28],.041,"yellow")
    box("Maza forged exterior",(0,.015,-.88),(.35,.20,.24),"graphite",.035)
    box("Maza central face",(0,.107,-.88),(.31,.035,.19),"steel",.013)
    for side in (-1,1):
        box("Impact pad",(side*.18,.017,-.88),(.075,.22,.25),"slate",.024)
        box("Safety impact accent",(side*.224,.015,-.88),(.021,.194,.215),"orange",.009)
    for z in [-.96,-.80]:fastener(z,.055,.17)
    return (0,0,-.35)
def pistol():
    grip_shell(0,0,.145,True)
    prism("RK-01 compact exterior",[(.105,.07),(.09,.218),(-.435,.22),(-.48,.19),(-.48,.095),(-.39,.065),(-.11,.062)],.16,"graphite",bevel=.022)
    prism("Raised stylized top shell",[(.085,.205),(.04,.245),(-.405,.245),(-.46,.216),(-.45,.178),(-.02,.18)],.165,"slate",bevel=.012)
    cheek_pair("Slate side facet",[(.045,.195),(-.36,.199),(-.41,.17),(-.12,.139),(.035,.144)],.085,"black")
    side_marks([-.08,-.115,-.15],.19,.092)
    # Blunt, solid decorative front with bright RK mark (not bore).
    box("Opaque front plate",(0,.143,-.486),(.147,.122,.018),"black",.009)
    box("Front industrial stripe",(0,.182,-.497),(.11,.012,.010),"yellow",.002)
    box("Top accent",(0,.253,-.37),(.065,.020,.055),"yellow",.006)
    for sign in (-1,1):badge(-.26,.135,.085,sign)
    return None
def shotgun():
    grip_shell(0,0,.151,True)
    stock_back(.16,.10)
    prism("RK-12 heavy shell",[(.13,.06),(.13,.23),(-.62,.23),(-.77,.18),(-.77,.09),(-.49,.035),(-.13,.045)],.185,"graphite",bevel=.022)
    prism("Raised solid front shroud",[(.02,.22),(-1.20,.22),(-1.29,.185),(-1.29,.095),(-.80,.09),(-.53,.11),(.02,.15)],.13,"slate",bevel=.016)
    closed_tip(-1.31,.157,.079,"black")
    box("Wide orange handrest",(0,.018,-.63),(.205,.13,.30),"orange",.021)
    for z in [-.75,-.70,-.65,-.60,-.55,-.50]:box("Handrest ridges",(0,-.041,z),(.198,.021,.022),"rubber",.006)
    cheek_pair("Shell exterior facet",[(-.07,.19),(-.45,.19),(-.50,.142),(-.22,.10),(-.07,.11)],.096,"black")
    side_marks([-.30,-.34,-.38],.16,.104,"yellow")
    for sign in (-1,1):badge(-.20,.151,.105,sign)
    return (0,.01,-.63)
def carbine():
    grip_shell(0,0,.151)
    stock_back(.15,.09)
    prism("RK-C3 fictional shell",[(.15,.06),(.15,.25),(-.53,.26),(-.75,.21),(-.88,.17),(-.70,.06),(-.18,.035)],.22,"graphite",bevel=.027)
    prism("Industrial front shroud",[(-.52,.23),(-1.00,.218),(-1.08,.178),(-1.08,.09),(-.94,.066),(-.60,.065)],.17,"teal",bevel=.021)
    closed_tip(-1.1,.14,.092,"black")
    box("Fictional illuminated front marking",(0,.141,-1.105),(.085,.035,.018),"cyan",.004)
    cheek_pair("Angular cheek facet",[(.10,.222),(-.40,.231),(-.59,.188),(-.31,.141),(.08,.12)],.114,"slate")
    cheek_pair("Strip inset",[(-.52,.207),(-.90,.185),(-.96,.133),(-.60,.138)],.092,"black")
    side_marks([-.65,-.72,-.79],.155,.100,"cyan")
    box("Support grip",(0,.012,-.58),(.20,.108,.245),"rubber",.018)
    box("Safety handrest strip",(0,-.041,-.58),(.186,.022,.225),"yellow",.006)
    box("Raised graphic spine",(0,.265,-.22),(.106,.048,.28),"black",.009)
    box("Abstract status cap",(0,.294,-.26),(.088,.019,.055),"cyan",.005)
    for sign in (-1,1):badge(-.20,.19,.123,sign)
    return (0,.0,-.57)
def precision():
    grip_shell(0,0,.148)
    stock_back(.21,.11)
    prism("RK-P9 long fictional exterior",[(.17,.055),(.18,.25),(-.58,.265),(-.79,.22),(-.82,.082),(-.40,.065),(-.18,.04)],.19,"graphite",bevel=.024)
    prism("Streamlined long solid shroud",[(-.54,.225),(-1.47,.192),(-1.52,.166),(-1.52,.095),(-1.15,.08),(-.64,.09)],.125,"slate",bevel=.015)
    box("Shroud accent",(0,.092,-1.14),(.106,.029,.40),"teal",.007)
    closed_tip(-1.54,.14,.064,"black")
    box("Opaque cyan end mark",(0,.14,-1.546),(.06,.025,.012),"cyan",.003)
    box("Precision support rest",(0,.019,-.63),(.18,.10,.31),"rubber",.02)
    cheek_pair("Long side fairing",[(.10,.225),(-.29,.231),(-.65,.197),(-.56,.136),(-.21,.13)],.102,"black")
    side_marks([-.42,-.48,-.54],.17,.11,"orange")
    # Abstract sealed display housing (purely exterior, not a real optic).
    box("Decorative sealed display base",(0,.28,-.16),(.14,.045,.235),"black",.012)
    prism("Fictional display pod",[(.025,.302),(.005,.394),(-.27,.405),(-.345,.367),(-.315,.30)],.14,"teal",bevel=.018)
    box("Sealed display gloss",(0,.36,-.341),(.11,.060,.012),"cyan",.007)
    for sign in (-1,1):badge(-.22,.18,.11,sign)
    return (0,.01,-.63)
def pulse_launcher():
    grip_shell(0,0,.185,True)
    stock_back(.17,.10)
    prism("RK Pulse industrial housing",[(.15,.06),(.12,.31),(-.24,.38),(-.74,.34),(-.91,.25),(-.91,.03),(-.65,-.11),(-.20,-.05)],.31,"teal",bevel=.038)
    prism("Pulse armored top",[(.10,.27),(-.18,.39),(-.69,.37),(-.80,.28),(-.65,.23),(-.20,.225)],.30,"graphite",bevel=.026)
    # Solid science-fiction canister exterior and luminous painted stripes.
    for sign in (-1,1):
        panel("Fictional cyan core graphic",[(-.23,.22),(-.66,.24),(-.74,.15),(-.62,.015),(-.28,.015)],sign*.159,"cyan",.022)
        panel("Core frame",[(-.22,.26),(-.71,.27),(-.80,.16),(-.69,-.01),(-.27,-.025)],sign*.153,"black",.018)
        for z in [-.30,-.44,-.58,-.71]:box("Core exterior retaining graphic",(sign*.181,.115,z),(.022,.218,.036),"graphite",.006,tilt=.10)
        badge(-.16,.20,.162,sign)
    # Blunt luminous solid cap makes the prop unambiguously sci-fi.
    rod("Decorative pulse nose",(0,.14,-.86),(0,.14,-1.10),.185,"graphite",16,.155)
    rod("Solid illuminated pulse display",(0,.14,-1.10),(0,.14,-1.115),.139,"cyan",16)
    rings([-1.065],.158,"yellow",(0,.14))
    box("Large palm rest",(0,-.09,-.57),(.235,.092,.26),"rubber",.026)
    box("Pulse industrial safety band",(0,-.136,-.57),(.215,.018,.245),"orange",.004)
    return (0,-.08,-.57)

MODELS={"broom":broom,"bat":bat,"pistol":pistol,"hammer":hammer,"shotgun":shotgun,"carbine":carbine,"precision":precision,"pulse_launcher":pulse_launcher}
def clear():
    bpy.ops.object.select_all(action="SELECT");bpy.ops.object.delete(use_global=False)
def consolidate(name):
    objs=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    for o in objs:
        bpy.context.view_layer.objects.active=o;o.select_set(True)
        for modifier in list(o.modifiers):
            try:bpy.ops.object.modifier_apply(modifier=modifier.name)
            except RuntimeError: pass
        o.select_set(False)
    for o in objs:o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0];bpy.ops.object.join()
    meshobj=bpy.context.object;meshobj.name=name+"_Exterior"
    # Weld by material slot to keep total draw calls bounded, preserve all faces.
    slots=list(meshobj.data.materials);unique=[];idx={}
    remap=[]
    for m in slots:
        if m.name not in idx:idx[m.name]=len(unique);unique.append(m)
        remap.append(idx[m.name])
    index_values=[remap[p.material_index] for p in meshobj.data.polygons]
    meshobj.data.materials.clear()
    for m in unique:meshobj.data.materials.append(m)
    for p,i in zip(meshobj.data.polygons,index_values):p.material_index=i
    bpy.context.scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    meshobj.data.calc_loop_triangles()
    return meshobj,len(meshobj.data.loop_triangles),len(unique)
def export(id,builder):
    clear()
    support=builder()
    model,tri,mats=consolidate("RK_"+id)
    assert 100<tri<BUDGET,(id,tri)
    z_span=max(v.co.y for v in model.data.vertices)-min(v.co.y for v in model.data.vertices)
    scale=TARGET_LENGTH[id]/z_span
    for vert in model.data.vertices:vert.co*=scale
    model.data.update()
    if support is not None:support=tuple(round(a*scale,5) for a in support)
    root=bpy.data.objects.new("RK_"+id,None);bpy.context.collection.objects.link(root);model.parent=root
    for name,p in [("GripPrimary",(0,0,0)),("GripSupport",support)]:
        if p is None:continue
        e=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(e);e.location=g(p);e.parent=root;e.empty_display_type="PLAIN_AXES"
    bpy.ops.object.select_all(action="DESELECT")
    for o in [root]+list(root.children):o.select_set(True)
    bpy.context.view_layer.objects.active=root
    path=OUT/f"weapon_{id}.glb"
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_selection=True,export_apply=True,export_yup=True,export_materials="EXPORT",export_cameras=False,export_lights=False)
    pts=[(v.co.x,v.co.z,-v.co.y) for v in model.data.vertices]
    lo=[round(min(x[i] for x in pts),5) for i in range(3)];hi=[round(max(x[i] for x in pts),5) for i in range(3)]
    data={"id":id,"triangles":tri,"material_surfaces":mats,"bounds_min_game":lo,"bounds_max_game":hi,"grip_primary":[0,0,0],"grip_support":support,"bytes":path.stat().st_size}
    print("RK ASSET",json.dumps(data),flush=True)
    return data
if __name__=="__main__":
    report=[export(id,builder) for id,builder in MODELS.items()]
    (OUT/"arsenal_geometry.json").write_text(json.dumps(report,indent=2)+"\n")
