#!/usr/bin/env python3
"""Original RK character assets. Run: blender -b -t 4 -P tools/art/build_rk_characters.py
Optional: append -- --preview /tmp/rk-models.png for an original model sheet.
Blender coordinates: X right, +Y forward, Z up. glTF conversion makes Godot -Z forward.
No external meshes, textures, or models are required.
"""
import bpy
import math
import sys
import argparse
from mathutils import Vector
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "characters"
OUT.mkdir(parents=True, exist_ok=True)
TAU = math.tau

def col(h):
    h = h.lstrip("#")
    srgb = [int(h[i:i+2], 16)/255 for i in (0,2,4)]
    return tuple((v/12.92 if v<=0.04045 else ((v+0.055)/1.055)**2.4) for v in srgb)+(1.0,)

def mix(a,b,t):
    return tuple(a[i]*(1-t)+b[i]*t for i in range(4))

def reset():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for data in list(bpy.data.meshes):
        if data.users == 0: bpy.data.meshes.remove(data)

def material(name, rough=.8, metallic=0.0, emission=None):
    if name in bpy.data.materials: return bpy.data.materials[name]
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    nodes=m.node_tree.nodes
    bs=nodes.get("Principled BSDF")
    bs.inputs["Roughness"].default_value=rough
    bs.inputs["Metallic"].default_value=metallic
    vc=nodes.new("ShaderNodeVertexColor")
    vc.layer_name="Color"
    m.node_tree.links.new(vc.outputs["Color"],bs.inputs["Base Color"])
    if emission:
        bs.inputs["Emission Color"].default_value=col(emission[0])
        bs.inputs["Emission Strength"].default_value=emission[1]
    return m

def empty(name, parent=None, pos=(0,0,0)):
    o=bpy.data.objects.new(name,None)
    bpy.context.collection.objects.link(o)
    o.parent=parent
    if parent:
        inv=parent.matrix_world.inverted()
        o.location=inv @ Vector(pos)
    else: o.location=pos
    bpy.context.view_layer.update()
    return o

class Mesh:
    def __init__(self):
        self.v=[]; self.f=[]; self.colors=[]; self.mat=[]
    def add(self,vs,fs,colors,slot=0):
        n=len(self.v)
        self.v.extend(vs)
        self.f.extend(tuple(n+i for i in f) for f in fs)
        self.colors.extend(colors if isinstance(colors,list) else [colors]*len(vs))
        self.mat.extend([slot]*len(fs))
    def el(self,p,r,c,seg=12,rings=8,slot=0,gradient=None):
        x,y,z=p; a,b,d=r
        vs=[(x,y,z-d)]; cs=[gradient(vs[0]) if gradient else c]
        for i in range(1,rings):
            th=-math.pi/2+math.pi*i/rings
            for j in range(seg):
                g=TAU*j/seg
                q=(x+a*math.cos(th)*math.cos(g),y+b*math.cos(th)*math.sin(g),z+d*math.sin(th))
                vs.append(q); cs.append(gradient(q) if gradient else c)
        vs.append((x,y,z+d));cs.append(gradient(vs[-1]) if gradient else c)
        fs=[]
        for j in range(seg): fs.append((0,1+(j+1)%seg,1+j))
        for i in range(rings-2):
            st=1+i*seg
            for j in range(seg):
                k=(j+1)%seg;fs.append((st+j,st+k,st+seg+k,st+seg+j))
        for j in range(seg): fs.append((len(vs)-1,1+(rings-2)*seg+j,1+(rings-2)*seg+(j+1)%seg))
        self.add(vs,fs,cs,slot)
    def tube(self,pts,rad,c,seg=10,slot=0,gradient=None):
        # A smooth ring loft along an arbitrary path. Each radius may be elliptical.
        pts=[Vector(p) for p in pts]; vs=[]; cs=[]; fs=[]
        for i,p in enumerate(pts):
            t=(pts[min(i+1,len(pts)-1)]-pts[max(0,i-1)]).normalized()
            ref=Vector((0,0,1)) if abs(t.z)<.92 else Vector((0,1,0))
            u=t.cross(ref).normalized(); v=t.cross(u).normalized()
            a,b=(rad[i],rad[i]) if isinstance(rad[i],(int,float)) else rad[i]
            for j in range(seg):
                ang=TAU*j/seg
                q=tuple(p+u*(a*math.cos(ang))+v*(b*math.sin(ang)))
                vs.append(q);cs.append(gradient(q) if gradient else c)
        for i in range(len(pts)-1):
            for j in range(seg):
                k=(j+1)%seg; a=i*seg; b=(i+1)*seg
                fs.append((a+j,a+k,b+k,b+j))
        fs.append(tuple(reversed(range(seg))))
        fs.append(tuple((len(pts)-1)*seg+j for j in range(seg)))
        self.add(vs,fs,cs,slot)
    def loft_y(self,rings,c,seg=16,slot=0,gradient=None):
        # rings are (y, z_center, half_width, half_height)
        vs=[]; cs=[]; fs=[]
        for y,z,w,h in rings:
            for j in range(seg):
                t=TAU*j/seg
                q=(w*math.cos(t),y,z+h*math.sin(t))
                vs.append(q);cs.append(gradient(q) if gradient else c)
        for i in range(len(rings)-1):
            a=i*seg;b=(i+1)*seg
            for j in range(seg):
                k=(j+1)%seg;fs.append((a+j,b+j,b+k,a+k))
        fs.append(tuple(range(seg)))
        fs.append(tuple(reversed([(len(rings)-1)*seg+j for j in range(seg)])))
        self.add(vs,fs,cs,slot)
    def box(self,p,s,c,slot=0,bevel=.01):
        # Beveled octagonal box, length X width Y height Z.
        x,y,z=p; a,b,d=[q/2 for q in s]
        e=min(bevel,a*.75,b*.75,d*.75)
        outline=[(-a+e,-b),(a-e,-b),(a,-b+e),(a,b-e),(a-e,b),(-a+e,b),(-a,b-e),(-a,-b+e)]
        vs=[(x+u,y+v,z+w) for w in(-d,d) for u,v in outline]
        fs=[tuple(reversed(range(8))),tuple(8+j for j in range(8))]
        for i in range(8):
            k=(i+1)%8;fs.append((i,k,k+8,i+8))
        self.add(vs,fs,c,slot)
    def ear(self,side,p,size,c,inside,seg=14,slot=0):
        # Rounded ear cup. Front of the ear faces +Y with rim and central bowl.
        x,y,z=p; w,h=size
        vs=[];cs=[];fs=[]
        for ring in range(4):
            radius=(0.12,0.60,0.91,1.0)[ring]
            depth=(0.0,0.010,0.024,0.002)[ring]
            for j in range(seg):
                a=TAU*j/seg
                q=(x+w*math.cos(a)*radius+side*.023*math.sin(a)*radius,
                   y+depth+side*.09*w*math.cos(a),
                   z+h*math.sin(a)*radius)
                vs.append(q);cs.append(mix(inside,c,(0.0,.12,.65,1.0)[ring]))
        # back disc
        vs.append((x,y-.035,z))
        cs.append(c)
        for i in range(3):
            for j in range(seg):
                k=(j+1)%seg;fs.append((i*seg+j,(i+1)*seg+j,(i+1)*seg+k,i*seg+k))
        fs.append(tuple(reversed(range(seg))))
        for j in range(seg): fs.append((3*seg+j,len(vs)-1,3*seg+(j+1)%seg))
        self.add(vs,fs,cs,slot)
    def object(self,name,parent,pivot,mats,smooth=True):
        # All supplied positions are global model-local. Place geometry relative to the pivot.
        pv=Vector(pivot)
        me=bpy.data.meshes.new(name+"Mesh")
        me.from_pydata([tuple(Vector(v)-pv) for v in self.v],[],self.f)
        me.update()
        attr=me.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="POINT")
        for a,c in zip(attr.data,self.colors): a.color=c
        me.color_attributes.active_color=attr
        for m in mats: me.materials.append(m)
        for i,p in enumerate(me.polygons):
            p.material_index=self.mat[i]
            p.use_smooth=smooth and len(p.vertices)<=4
        obj=bpy.data.objects.new(name,me)
        bpy.context.collection.objects.link(obj)
        obj.parent=parent
        if parent: obj.location=parent.matrix_world.inverted() @ pv
        else:obj.location=pv
        bpy.context.view_layer.update()
        return obj

RAT={
 "mouse":dict(base="#887d6f",top="#594f48",belly="#a99b87",nose="#b48990",ear="#9a726e",eye="#21171c",w=.84,h=.84,l=.82,tail=1.18),
 "common":dict(base="#6f5946",top="#352e2b",belly="#9a8065",nose="#78524f",ear="#885b58",eye="#201719",w=1.0,h=1.0,l=1.0,tail=1.0),
 "fast":dict(base="#444650",top="#1c202a",belly="#77736e",nose="#916f86",ear="#ae869e",eye="#30262a",w=.82,h=.87,l=1.06,tail=1.15),
 "mutant":dict(base="#73515e",top="#37293e",belly="#b88e97",nose="#935665",ear="#ae6c81",eye="#ff761e",w=1.13,h=1.08,l=.98,tail=.89),
 "radio":dict(base="#55743d",top="#263e37",belly="#a3c07b",nose="#55866b",ear="#94dc76",eye="#ccff42",w=.98,h=1.04,l=1.0,tail=1.03),
 "tank":dict(base="#46535b",top="#29333c",belly="#798b88",nose="#6c757a",ear="#9d9a9b",eye="#ec7643",w=1.15,h=1.10,l=.91,tail=.76),
 "gold":dict(base="#d39b30",top="#86501d",belly="#ffe29b",nose="#b97928",ear="#f7c86c",eye="#fff7c2",w=.96,h=.97,l=1.0,tail=1.02)
}

def build_rat(species, lite=False, name=None):
    d=RAT[species]; label=name or "Rat_"+species+("_Lite" if lite else "")
    root=empty(label)
    base,top,belly,nose,ear,eye=[col(d[k]) for k in ("base","top","belly","nose","ear","eye")]
    skin=material("RK_Rat_Gold" if species=="gold" else "RK_Rat_Organic",.41 if species=="gold" else .86,.43 if species=="gold" else 0.0)
    glow=material("RK_Rat_Glow_"+species,.48,0.0, (d["eye"],.8 if species=="gold" else 1.1))
    bare=material("RK_Rat_BareSkin",.68,0.0)
    wet=material("RK_Rat_EyeNose",.27,0.0)
    keratin=material("RK_Rat_Keratin",.61,0.0)
    mats=[skin,glow,bare,wet,keratin]
    seg=10 if lite else 22
    s=d["w"]; h=d["h"]; lm=d["l"]
    def p(x,y,z):return (x*s,y*lm,z*h)
    def fur(q):
        z=q[2]/h
        c=mix(belly,base,max(0,min(1,(z-.075)/.20)))
        c=mix(c,top,max(0,min(1,(z-.25)/.27))*.70)
        # Soft dorsal stripe and deterministic subtle mottling, part of the mesh colors.
        c=mix(c,top,.18*max(0,1-abs(q[0])/.12)*max(0,min(1,(z-.30)*6)))
        patch=.5+.5*math.sin(q[0]*23+q[1]*17+q[2]*26)*math.cos(q[1]*14-q[2]*13)
        streak=.5+.5*math.sin(q[0]*81+q[1]*23+q[2]*37)
        stain=.5+.5*math.sin(q[0]*7+q[1]*21-q[2]*15)*math.sin(q[1]*13+q[2]*8)
        return mix(mix(mix(c,top,.31*patch),base,.12*streak),col("#332c24"),.16*stain) if species!="gold" else mix(c,base,.08*streak)
    body=Mesh()
    rings=[(-.40,.219,.052,.078),(-.36,.245,.135,.145),(-.30,.265,.204,.190),
           (-.19,.273,.249,.207),(-.05,.272,.262,.208),(.08,.253,.234,.191),
           (.19,.245,.201,.164),(.29,.249,.164,.136),(.36,.250,.108,.103),(.38,.25,.065,.077)]
    if lite:rings=rings[::2]+[rings[-1]]
    body.loft_y([(y*lm,z*h,w*s,h2*h) for y,z,w,h2 in rings],base,seg,gradient=fur)
    # Raised shoulder silhouette and rump; organic mutated forms rather than recolors.
    if species in ("mutant","tank"):
        for side in (-1,1):
            body.el(p(side*.145,.12,.30),(.13*s,.19*lm,.16*h),base,seg,6 if lite else 8,gradient=fur)
    if species=="fast":
        # Two long dark dorsal ridges and slender body silhouette.
        for side in (-1,1):
            body.tube([p(side*.08,-.28,.38),p(side*.08,-.08,.45),p(side*.055,.18,.405)],[.023,.028,.012],top,6 if lite else 8)
    if species=="tank":
        for j,y in enumerate((-.25,-.095,.065,.215)):
            # Chitin shields: broad pointed bevelled pieces, not cubes.
            ww=(.16,.24,.235,.17)[j]*s
            z=(.36,.42,.425,.37)[j]*h
            body.loft_y([(y*lm-.075,z,ww*.64,.030),(y*lm-.035,z+.018,ww,.065),(y*lm+.065,z,ww*.78,.030)],col("#65727a"),10 if lite else 14)
            body.tube([(-ww*.76,y*lm,z+.03),(0,y*lm-.05,z+.075),(ww*.76,y*lm,z+.03)],[.018,.025,.018],col("#9ca8a3"),6)
    elif species=="radio":
        for side in (-1,1):
            for j,(y,z,r) in enumerate(((-.17,.34,.072),(.00,.40,.078),(.18,.34,.059))):
                body.el(p(side*.17,y,z),(r*s,r*1.1,r*h),col("#a5eb78"),8 if lite else 12,5 if lite else 7,slot=1)
            if not lite:
                body.tube([p(side*.21,-.27,.30),p(side*.245,-.13,.29),p(side*.24,.08,.34),p(side*.18,.23,.30)],
                          [.008,.014,.012,.008],col("#93ed60"),6,slot=1)
    elif species=="mutant":
        for j,y in enumerate((-.20,-.07,.07,.21)):
            # Bent bony ridges along shoulder line.
            body.tube([p(0,y,.39),p(0,y-.018,.49+(j%2)*.018),p(0,y-.065,.51)],[(.047,.048),(.025,.027),(.003,.003)],mix(base,top,.5),8 if lite else 10)
    # A restrained irregular guard-hair silhouette on the detailed mesh.
    # Tufts share the same fur surface and do not create additional nodes.
    if not lite and species!="gold":
        for j in range(18):
            y=-.30+j*.032
            side=-1 if j%2==0 else 1
            x=side*(.035+.043*math.sin(j*2.19))
            z=.442+.022*math.sin(j*.62)
            body.tube([p(x,y,z-.012),p(x+side*.010,y-.012,z+.015),p(x+side*.019,y-.038,z+.022)],
                      [.012,.008,.0015],mix(top,base,.18),4,gradient=fur)
    body.object("RatBody",root,(0,0,0),mats)
    head=Mesh()
    # Snout has accurate sloping profile: wide skull, tapered muzzle.
    skull=[(.21,.259,.115,.13),(.265,.282,.168,.143),(.31,.287,.189,.141),
           (.39,.266,.159,.121),(.46,.226,.119,.098),(.52,.190,.077,.072),(.575,.165,.048,.047),(.615,.158,.022,.025)]
    if lite:skull=[skull[i] for i in (0,2,4,7)]
    head.loft_y([(y*lm,z*h,w*s,h2*h) for y,z,w,h2 in skull],base,seg,gradient=fur)
    head.el(p(0,.610,.157),(.052*s,.036*lm,.035*h),nose,10 if lite else 16,6 if lite else 9,slot=3)
    for side in (-1,1):
        eyex=.144 if species!="tank" else .150
        head.el(p(side*eyex,.415,.295),(.034*s,.036*lm,.027*h),mix(top,base,.12),8 if lite else 12,6)
        head.el(p(side*(eyex+.022),.427,.298),(.017*s,.020*lm,.017*h),eye,8 if lite else 14,7,slot=1 if species in ("mutant","radio","tank","gold") else 3)
        if not lite:head.el(p(side*(eyex+.034),.437,.309),(.003,.004,.003),col("#827b72"),6,5,slot=3)
        ear_w=(.09 if species not in ("fast","tank") else .105 if species=="fast" else .061)
        ear_h=(.105 if species not in ("fast","tank") else .12 if species=="fast" else .071)
        if species=="mouse": ear_w,ear_h=.115,.12
        if species!="gold":ear_w*=.86;ear_h*=.86
        head.ear(side,p(side*.145,.286,.402),(ear_w*s,ear_h*h),mix(base,top,.24),ear,10 if lite else 18,slot=2)
        if not lite:
            # Three sparse whiskers per side. They are mesh tubes, not hair particles.
            for j in range(4):
                head.tube([p(side*.061,.548,.16+j*.019),p(side*.17,.563-j*.023,.17+j*.026),p(side*.253,.533-j*.032,.163+j*.035)],
                          [.0038,.0023,.0012],col("#a79c8f") if species!="gold" else col("#ffdd90"),5,slot=4)
        if species in ("mutant","tank"):
            # Small stylized bony cheek guards, readable as mutant anatomy.
            head.el(p(side*.14,.38,.225),(.084*s,.10*lm,.065*h),mix(base,top,.5),10,6)
    if species not in ("gold","mutant","tank"):
        for side in (-1,1):
            head.tube([p(side*.022,.594,.127),p(side*.024,.616,.103),p(side*.024,.610,.087)],[.015,.011,.006],col("#b99c65"),6,slot=4)
    if species in ("mutant","tank"):
        for side in (-1,1):
            head.tube([p(side*.047,.547,.126),p(side*.052,.566,.083),p(side*.047,.587,.061)],[.021,.013,.004],col("#e0c8a1"),7,slot=4)
    head.object("RatHead",root,p(0,.27,.25),mats)
    # Four genuine articulated pivots with identifiable paws.
    for side,lr in ((-1,"L"),(1,"R")):
        for front,fb in ((True,"Front"),(False,"Rear")):
            leg=Mesh();xx=side*(.155 if front else .193); yy=.20 if front else -.21
            pivot=p(xx,yy,.18 if front else .20)
            leg.tube([pivot,p(xx+side*.026,yy-.048,.105),p(xx+side*.029,yy+.016,.074)],
                [(.067*s,.070*h),(.055*s,.06*h),(.038*s,.043*h)],base,8 if lite else 12,gradient=fur)
            leg.el(p(xx+side*.029,yy+.075,.035),(.056*s,.083*lm,.032*h),mix(nose,base,.40),8 if lite else 14,5 if lite else 7,slot=2)
            if not lite:
                for toe in range(4 if front else 5):
                    tx=xx+side*.03+(toe-(1.5 if front else 2.0))*.021
                    length=.145+.022*(1.0-abs(toe-(1.5 if front else 2.0))/2.0)
                    leg.tube([p(tx,yy+.095,.032),p(tx,yy+length-.02,.022),p(tx,yy+length,.017)],
                             [.010,.008,.006],mix(nose,base,.29),6,slot=2)
                    leg.tube([p(tx,yy+length-.005,.020),p(tx,yy+length+.018,.014),p(tx,yy+length+.028,.008)],
                             [.007,.005,.0015],mix(col("#917849"),belly,.25),5,slot=4)
            leg.object("Leg"+fb+lr,root,pivot,mats)
    # Two nested segments allow a flexible tail while avoiding a bone per ring.
    tail_len=.60*d["tail"]
    tail_start=p(0,-.36,.125)
    tail_mid=p(.043,-.36-tail_len*.50,.078)
    tail_end=p(.135,-.36-tail_len,.055)
    t1=Mesh()
    t1.tube([tail_start,p(.012,-.36-tail_len*.18,.102),tail_mid],[.041*h,.035*h,.026*h],mix(nose,base,.25),8 if lite else 16,slot=2)
    tail_a=t1.object("TailBase",root,tail_start,mats)
    t2=Mesh()
    t2.tube([tail_mid,p(.075,-.36-tail_len*.76,.060),tail_end],[.026*h,.018*h,.005*h],mix(nose,base,.18),8 if lite else 16,slot=2)
    t2.object("TailTip",tail_a,tail_mid,mats)
    return root

# Exterminator: tailored hazardous-material suit, layered respirator and
# industrial utility harness. Body proportion near human, not a stick figure.
def build_exterminator():
    root=empty("RKExterminator")
    gear=material("RK_Gear",.65,.04)
    fabric=material("RK_SuitFabric",.89,0)
    visor=material("RK_Visor",.20,.30)
    mats=[gear,fabric,visor]
    dark=col("#263139"); rubber=col("#111b21"); pad=col("#3c4748")
    light=col("#d9dfc6"); metal=col("#7b9091"); yellow=col("#e7b438")
    white=col("#f2f2e9"); cloth=col("#e4e4de"); fold=col("#b6b8af")
    def cloth_shade(q):
        return mix(cloth,fold,.15+.10*(.5+.5*math.sin(q[2]*34+q[0]*19)))
    # Stable pelvis separate from the chest rig for future animation.
    pelvis=Mesh()
    pelvis.tube([(0,0,.945),(0,0,1.05),(0,0,1.174)],[(.225,.166),(.255,.180),(.22,.145)],cloth,18,slot=1,gradient=cloth_shade)
    pelvis.tube([(0,0,1.03),(0,0,1.095)],[ (.255,.185),(.255,.185)],rubber,20)
    pelvis.box((0,.184,1.06),(.112,.055,.08),metal,bevel=.013)
    pelvis.box((0,.212,1.06),(.062,.014,.04),rubber,bevel=.005)
    for side in (-1,1):
        pelvis.box((side*.205,.13,1.02),(.122,.105,.16),dark,bevel=.025)
        pelvis.box((side*.205,.191,1.065),(.118,.025,.045),pad)
    pelvis.object("Pelvis",root,(0,0,1.02),mats)
    body=Mesh()
    body.tube([(0,0,1.06),(0,0,1.17),(0,0,1.32),(0,0,1.48),(0,-.008,1.59),(0,-.005,1.65)],
       [(.22,.14),(.234,.147),(.257,.169),(.313,.166),(.295,.14),(.142,.116)],cloth,20,slot=1,gradient=cloth_shade)
    # Torso zip, contrasting center entry and shoulder straps.
    body.tube([(0,.155,1.09),(0,.177,1.31),(0,.174,1.52),(0,.117,1.64)],[.011,.011,.011,.011],rubber,8)
    body.box((0,.187,1.44),(.366,.069,.29),dark,bevel=.035)
    body.box((0,.226,1.455),(.315,.025,.205),pad,bevel=.024)
    body.box((0,.245,1.50),(.177,.016,.044),yellow,bevel=.007)
    # Raised stencil RK: six narrow bars as a stylized original monogram.
    for a,b in [
      ((-.064,.256,1.479),(-.064,.256,1.522)), 
      ((-.064,.256,1.522),(-.022,.256,1.522)),
      ((-.022,.256,1.522),(-.022,.256,1.503)),
      ((-.064,.256,1.503),(-.022,.256,1.503)),
      ((-.047,.256,1.503),(-.015,.256,1.478)),
      ((.010,.256,1.479),(.010,.256,1.522)),
      ((.010,.256,1.500),(.056,.256,1.522)),
      ((.010,.256,1.500),(.056,.256,1.478))]:
        body.tube([(-a[0],a[1],a[2]),(-b[0],b[1],b[2])],[.0048,.0048],rubber,6)
    for side in (-1,1):
        body.tube([(side*.18,.134,1.595),(side*.201,.185,1.51),
                   (side*.19,.177,1.31),(side*.185,.14,1.12)],[.025,.031,.031,.025],rubber,10)
        body.box((side*.191,.207,1.22),(.11,.07,.13),dark,bevel=.012)
        body.box((side*.191,.245,1.265),(.112,.018,.036),yellow,bevel=.006)
        body.tube([(side*.22,.03,1.08),(side*.249,.03,1.26),(side*.29,.02,1.47)],[.008,.008,.008],fold,6,slot=1)
    # Compact back-mounted equipment tank and protective frame.
    body.box((0,-.197,1.37),(.386,.185,.468),rubber,bevel=.035)
    for side in (-1,1):
        body.tube([(side*.104,-.295,1.17),(side*.104,-.295,1.50)], [.092,.092],pad,14)
        body.el((side*.104,-.295,1.50),(.092,.092,.056),metal,14,8)
        body.el((side*.104,-.295,1.17),(.092,.092,.050),dark,14,8)
        body.tube([(side*.104,-.295,1.225),(side*.104,-.295,1.258)],[.096,.096],yellow,14)
    body.tube([(.105,-.31,1.54),(.19,-.30,1.62),(.27,-.20,1.58),(.30,-.09,1.49)],[.022,.026,.025,.021],rubber,9)
    body.object("Torso",root,(0,0,1.08),mats)
    # Head: shaped hood, deep face-seal and dual-filter respirator.
    head=Mesh()
    head.tube([(0,-.005,1.58),(0,-.008,1.70)],[.10,.115],rubber,16)
    head.el((0,-.030,1.838),(.207,.187,.258),cloth,22,12,slot=1,gradient=cloth_shade)
    head.tube([(0,-.06,2.065),(0,.055,2.025),(0,.126,1.955)],[.008,.009,.007],fold,8,slot=1)
    # Angular eye seal, wide two-panel visor with stylized tinted glass.
    head.el((0,.119,1.865),(.183,.099,.177),rubber,20,10)
    head.el((0,.177,1.922),(.161,.067,.097),dark,20,10)
    for side in (-1,1):
        head.el((side*.079,.220,1.925),(.075,.043,.070),col("#3e8187"),16,9,slot=2)
        head.tube([(side*.123,.24,1.955),(side*.098,.257,1.969),(side*.065,.260,1.972)],[.004,.006,.003],col("#b5e1df"),6,slot=2)
        head.tube([(side*.176,.10,1.914),(side*.195,.035,1.904),(side*.183,-.07,1.895)],[.018,.020,.018],rubber,8)
    head.el((0,.184,1.780),(.135,.105,.111),dark,18,10)
    head.el((0,.263,1.775),(.074,.039,.074),pad,16,8)
    head.tube([(0,.268,1.741),(0,.300,1.741)],[.04,.04],rubber,12)
    for side in (-1,1):
        a=(side*.112,.194,1.765);b=(side*.173,.248,1.741)
        head.tube([a,b],[.069,.069],rubber,14)
        head.tube([b,(side*.186,.257,1.736)],[.073,.073],yellow,14)
        head.tube([(side*.186,.257,1.736),(side*.197,.266,1.732)],[.062,.062],dark,14)
        for j in range(5):
            head.box((side*.196,.274,1.701+j*.014),(.035,.015,.006),metal,bevel=.002)
    head.object("Head",root,(0,0,1.64),mats)
    # Anatomical legs, articulated at hips and knees, rugged kneepads and boots.
    for side,lr in ((-1,"L"),(1,"R")):
        x=side*.15
        thigh=Mesh()
        thigh.tube([(x,0,1.03),(x+side*.015,.009,.88),(x+side*.024,.018,.68),(x+side*.028,.035,.56)],
           [(.135,.132),(.128,.131),(.112,.111),(.107,.104)],cloth,16,slot=1,gradient=cloth_shade)
        thigh.box((x+side*.103,.025,.79),(.098,.17,.18),dark,bevel=.022)
        thigh.box((x+side*.13,.048,.84),(.063,.136,.064),pad,bevel=.01)
        th=thigh.object("Thigh"+lr,root,(x,0,1.03),mats)
        knee=Mesh()
        kx=x+side*.028
        knee.tube([(kx,.032,.58),(kx,.010,.43),(kx,-.007,.29),(kx,-.005,.19)],
             [(.108,.106),(.104,.095),(.09,.085),(.092,.086)],cloth,16,slot=1,gradient=cloth_shade)
        knee.el((kx,.129,.536),(.116,.06,.13),dark,14,8)
        knee.box((kx,.172,.54),(.145,.036,.125),pad,bevel=.028)
        knee.tube([(kx,-.003,.335),(kx,-.003,.373)],[(.104,.101),(.104,.101)],light,16)
        # Footwear with elongated sole vs block shoes.
        knee.el((kx,.072,.124),(.119,.220,.107),rubber,18,9)
        knee.tube([(kx,-.024,.23),(kx,-.012,.108)],[(.100,.098),(.108,.112)],dark,14)
        knee.box((kx,.075,.043),(.244,.422,.075),rubber,bevel=.033)
        for j in range(5):
            knee.box((kx,.230-j*.074,.013),(.217,.035,.021),pad,bevel=.006)
        knee.object("Shin"+lr,th,(kx,.032,.58),mats)
    # Bendy protective sleeves, elbow and glove pivots. Rest pose holds the
    # existing RK weapon at the hand, with the other hand forward as support.
    for side,lr in ((-1,"L"),(1,"R")):
        shoulder=(side*.292,.010,1.515)
        elbow=(side*.402,.107,1.265)
        wrist=(side*.245,.368,1.235) if side==1 else (side*.172,.415,1.20)
        arm=Mesh()
        arm.tube([shoulder,(side*.365,.035,1.43),elbow],[(.119,.117),(.119,.105),(.092,.092)],cloth,16,slot=1,gradient=cloth_shade)
        arm.el((side*.327,.008,1.505),(.127,.126,.135),dark,14,8)
        arm.box((side*.354,.112,1.49),(.13,.038,.10),pad,bevel=.020)
        arm.el(elbow,(.104,.106,.099),rubber,12,7)
        upper=arm.object("UpperArm"+lr,root,shoulder,mats)
        lower=Mesh()
        mid=tuple((elbow[i]+wrist[i])/2 for i in range(3))
        lower.tube([elbow,mid,wrist],[(.094,.094),(.091,.089),(.064,.066)],cloth,16,slot=1,gradient=cloth_shade)
        lower.tube([tuple(mid[i]*.27+wrist[i]*.73 for i in range(3)),wrist],[.073,.073],light,12)
        lower.el((wrist[0],wrist[1]+.068,wrist[2]),(.076,.106,.072),rubber,14,8)
        lower.el((wrist[0]-side*.056,wrist[1]+.075,wrist[2]-.014),(.036,.071,.042),dark,10,6)
        for j in range(3):
            lower.el((wrist[0]+(j-1)*.035,wrist[1]+.132,wrist[2]-.017),(.024,.043,.026),pad,8,5)
        lower.object("Forearm"+lr,upper,elbow,mats)
    return root

def export(root,fname):
    bpy.ops.object.select_all(action="DESELECT")
    def sel(o):
        o.select_set(True)
        for c in o.children: sel(c)
    sel(root)
    bpy.context.view_layer.objects.active=root
    bpy.ops.export_scene.gltf(filepath=str(OUT/fname),export_format="GLB",use_selection=True,
        export_yup=True,export_apply=False,export_texcoords=False,export_normals=True,
        export_materials="EXPORT",export_animations=False,
        export_vertex_color="MATERIAL")

def preview(path):
    # Two-row model lineup; avatar on left, six scaled-up specimens on right.
    reset()
    hero=build_exterminator()
    hero.location=(2.78,.05,0)
    # Tint the preview's cloth vertices only. Runtime tints RK_SuitFabric in Godot.
    tint=col("#eab63a")
    def tint_fabric(obj):
        if obj.type=="MESH":
            fabric_ids={i for i,m in enumerate(obj.data.materials) if m.name=="RK_SuitFabric"}
            inds={i for poly in obj.data.polygons if poly.material_index in fabric_ids for i in poly.vertices}
            attr=obj.data.color_attributes.get("Color")
            for i in inds:
                c=attr.data[i].color
                attr.data[i].color=tuple(c[j]*tint[j] for j in range(3))+(1,)
        for c in obj.children:tint_fabric(c)
    tint_fabric(hero)
    for i,species in enumerate(RAT):
        root=build_rat(species,name="Preview_"+species)
        root.location=(1.03-(i%4)*1.48,1.0-(i//4)*1.83,0)
        root.rotation_euler.z=math.radians(-55)
        root.scale=((.84 if species=="mouse" else 1.05),)*3
        # label on its own small pedestal.
        bpy.ops.object.text_add(location=(root.location.x,root.location.y+.66,.025))
        t=bpy.context.object;t.data.body={"mouse":"RATÓN","common":"COMÚN","fast":"VELOZ","mutant":"MUTANTE","radio":"RADIACTIVA","tank":"TANQUE","gold":"DORADA"}[species];t.data.size=.165;t.data.align_x="CENTER"
        t.rotation_euler=(0,0,math.pi)
        tm=bpy.data.materials.new("Label_"+species);tm.diffuse_color=(.8,.86,.82,1)
        t.data.materials.append(tm)
    bpy.ops.mesh.primitive_plane_add(size=30,location=(0,0,-.035))
    plane=bpy.context.object
    fm=bpy.data.materials.new("ShowroomFloor");fm.diffuse_color=(.085,.115,.12,1)
    fm.use_nodes=True;fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value=(.055,.074,.077,1)
    fm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value=.82
    plane.data.materials.append(fm)
    def light(name, loc, power, size, color):
        bpy.ops.object.light_add(type='AREA',location=loc)
        o=bpy.context.object;o.name=name;o.data.energy=power;o.data.shape='DISK';o.data.size=size;o.data.color=color
        o.rotation_euler=(Vector((0,0,.6))-o.location).to_track_quat('-Z','Y').to_euler()
    light('Key',(-4,5,7),1000,6,(1,.89,.73))
    light('Fill',(5,2,5),1100,5,(.70,.84,1))
    light('Rim',(1,-5,6),1000,4,(.85,1,.91))
    bpy.ops.object.camera_add(location=(0,9.6,6.8))
    cam=bpy.context.object
    cam.rotation_euler=(Vector((.05,.12,.70))-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.type='ORTHO';cam.data.ortho_scale=8.0
    scene=bpy.context.scene;scene.camera=cam;scene.render.engine='CYCLES';scene.cycles.samples=48;scene.cycles.use_denoising=False
    scene.render.resolution_x=1500;scene.render.resolution_y=850;scene.render.resolution_percentage=100
    scene.world.color=(.22,.22,.22)
    scene.render.filepath=str(path)
    if path.suffix.lower() in (".jpg",".jpeg"):
        scene.render.image_settings.file_format="JPEG"
        scene.render.image_settings.quality=91
    bpy.ops.render.render(write_still=True)

def main():
    args=argparse.ArgumentParser()
    args.add_argument("--preview",type=Path)
    args.add_argument("--only",choices=[*RAT,"exterminator"])
    args.add_argument("--preview-only",action="store_true")
    args.add_argument("--rats-only",action="store_true")
    opts=args.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    if opts.preview_only:
        if not opts.preview: raise ValueError("--preview-only requires --preview")
        preview(opts.preview)
        return
    if not opts.rats_only and opts.only in (None,"exterminator"):
        reset()
        hero=build_exterminator()
        export(hero,"exterminator.glb")
    for species in RAT:
        if opts.only not in (None,species): continue
        for lite in (False,True):
            reset()
            r=build_rat(species,lite)
            export(r,"rat_"+species+("_lite" if lite else "")+".glb")
    if opts.preview: preview(opts.preview)
    print("RK_ASSETS_OK",len(list(OUT.glob("*.glb"))))
if __name__=="__main__":main()
