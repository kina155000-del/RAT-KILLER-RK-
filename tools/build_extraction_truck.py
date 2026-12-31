"""Original low-poly RK exterminator pickup. Blender 4.3+, render-free asset build."""
import bpy, math, os
from mathutils import Vector
from math import pi
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
out=os.path.join(os.path.dirname(__file__),'..','assets','vehicles','rk_extraction_pickup.glb')
def mat(n,c,metal=0,rough=.45,alpha=1):
 m=bpy.data.materials.new(n);m.diffuse_color=(*c,alpha);m.use_nodes=True
 p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*c,alpha);p.inputs['Metallic'].default_value=metal;p.inputs['Roughness'].default_value=rough;p.inputs['Alpha'].default_value=alpha
 if alpha<1:m.surface_render_method='DITHERED'
 return m
body=mat('Graphite satin',(.065,.115,.125),.45,.38); gold=mat('Industrial ochre',(.86,.57,.105),.22,.43); black=mat('Chassis rubber',(.023,.029,.031),.05,.86); steel=mat('Brushed steel',(.32,.37,.39),.75,.35); tint=mat('Cab glass',(.24,.42,.49),.0,.22,.23); white=mat('Ivory marking',(.92,.88,.65),.1,.44); red=mat('Tail lamp red',(.58,.035,.028),.12,.28); head=mat('Headlamp frosted',(.87,.92,.94),.1,.22); interior=mat('Slate upholstery',(.12,.15,.16),.03,.83); amber=mat('Amber roof lights',(.96,.50,.045),.05,.22)
def bevel(o,amount=.04,segments=2):
 if amount:
  b=o.modifiers.new('Soft edges','BEVEL');b.width=amount;b.segments=segments
  b.affect='EDGES'
  n=o.modifiers.new('Weighted normals','WEIGHTED_NORMAL')
 return o
def box(n,loc,size,m,bev=.035,rot=None,parent=None):
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.name=n;o.dimensions=size;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if rot:o.rotation_euler=rot
 o.data.materials.append(m);bevel(o,bev)
 if parent:o.parent=parent
 return o
def mesh(n,vs,faces,m,b=.02):
 me=bpy.data.meshes.new(n);me.from_pydata(vs,[],faces);me.update();o=bpy.data.objects.new(n,me);bpy.context.collection.objects.link(o);o.data.materials.append(m);bevel(o,b)
 return o
def prism(n,section,halfwidth,m,b=.03):
 vs=[(x,y,z) for x in [-halfwidth,halfwidth] for y,z in section];l=len(section)
 faces=[tuple(range(l-1,-1,-1)),tuple(range(l,2*l))]+[(i,(i+1)%l,(i+1)%l+l,i+l) for i in range(l)]
 return mesh(n,vs,faces,m,b)
def cylinder(n,loc,r,depth,m,rotation=(0,0,0),parent=None,verts=16):
 bpy.ops.mesh.primitive_cylinder_add(vertices=verts,radius=r,depth=depth,location=loc,rotation=rotation)
 o=bpy.context.object;o.name=n;o.data.materials.append(m);bevel(o,.018)
 if parent:o.parent=parent
 return o
def beam(n,a,b,width,m):
 a,b=Vector(a),Vector(b);o=box(n,(a+b)/2,(width,width,(b-a).length),m,.008);o.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler();return o
def txt(n,text,loc,size,m,rot):
 bpy.ops.object.text_add(location=loc,rotation=rot);o=bpy.context.object;o.name=n;o.data.body=text;o.data.align_x='CENTER';o.data.align_y='CENTER';o.data.size=size;o.data.extrude=.0015;o.data.materials.append(m);bpy.ops.object.convert(target='MESH');return bpy.context.object
# chassis, stepped wheel arches, bumpers, side sills
box('Main frame',(0,0,.54),(1.83,4.88,.27),black,.07)
box('Underbody', (0,0,.72),(1.93,4.48,.32),body,.10)
# hood and engine bonnet are only stylized solid exterior
prism('Sculpted bonnet',[(.78,.7),(2.40,.7),(2.55,.97),(2.35,1.27),(1.0,1.37),(.78,1.24)],1.00,body,.07)
box('Bonnet center inset',(0,1.72,1.315),(1.32,1.15,.035),gold,.018)
box('Grille front',(0,2.51,1.02),(1.40,.07,.35),black,.05)
for i in range(5):box('Grille slat',(0,2.556,.90+i*.052),(1.27,.028,.018),steel,.004)
box('Front bumper',(0,2.57,.62),(2.09,.29,.30),steel,.055)
box('Skid guard',(0,2.64,.45),(1.27,.17,.16),black,.025)
for x in [-.82,.82]:
 box('Front lamp',(x,2.49,1.08),(.37,.12,.22),head,.036)
 box('Amber indicator',(x,2.54,.86),(.26,.09,.075),amber,.018)
 box('Front tow accent',(x,2.72,.58),(.22,.07,.075),gold,.012)
# Cab body lower and floor
box('Cab lower',(0,.35,.92),(2.03,1.55,.56),body,.08)
box('Cab floor',(0,.37,1.13),(1.82,1.56,.11),black,.025)
# cabin roof and metal frame; glass transparent so cabin view sees road
box('Raised cab roof',(0,.35,2.06),(1.98,1.47,.15),body,.07)
box('Roof highlight',(0,.36,2.14),(1.50,1.08,.025),gold,.01)
for x in [-.91,.91]:
 beam('Windshield A pillar',(x,1.13,1.22),(x,.90,2.02),.12,body)
 beam('Back pillar',(x,-.43,1.22),(x,-.36,2.02),.15,body)
 beam('Upper door rail',(x,-.36,1.97),(x,.90,1.97),.09,body)
 box('Door panel',(x,.35,1.25),(.13,1.46,.33),body,.035)
 box('Door industrial swash',(x*1.026,.31,1.29),(.025,1.20,.18),gold,.009)
 box('Door handle',(x*1.058,-.09,1.49),(.075,.21,.075),steel,.016)
 box('Running step',(x*1.105,.34,.61),(.18,1.50,.13),black,.025)
 box('Mirror arm',(x*1.10,.97,1.68),(.24,.12,.08),black,.016)
 box('Side mirror',(x*1.21,.97,1.72),(.20,.32,.23),body,.045)
 # side window framed transparent
 mesh('Side window',[(x*1.012,-.32,1.48),(x*1.012,.98,1.48),(x*1.012,.83,1.93),(x*1.012,-.30,1.93)],[(0,1,2,3)],tint,0)
 # branding both sides; white marking over mustard
 txt('RK door badge','RK',(x*1.048,.47,1.31),.19,black,(pi/2,0,pi/2 if x>0 else -pi/2))
 txt('Service side text','EXTERMINIO',(x*1.049,.01,1.31),.066,black,(pi/2,0,pi/2 if x>0 else -pi/2))
mesh('Windshield',[(-.88,1.10,1.38),(.88,1.10,1.38),(.88,.85,1.97),(-.88,.85,1.97)],[(0,1,2,3)],tint,0)
mesh('Rear glass',[(-.85,-.40,1.46),(-.85,-.35,1.96),(.85,-.35,1.96),(.85,-.40,1.46)],[(0,1,2,3)],tint,0)
box('Dashboard',(0,.83,1.39),(1.67,.42,.22),black,.06)
box('Instrument cluster',(-.47,.64,1.52),(.43,.18,.14),interior,.04)
box('Console',(0,.45,1.29),(.25,.60,.24),steel,.03)
for x in [-.48,.48]:
 box('Seat cushion',(x,.10,1.26),(.68,.61,.20),interior,.08)
 box('Seat back',(x,-.16,1.55),(.66,.18,.58),interior,.07,(-.14,0,0))
 box('Seat headrest',(x,-.22,1.90),(.33,.17,.23),interior,.06)
# steering wheel in actual cabin
bpy.ops.mesh.primitive_torus_add(major_radius=.195,minor_radius=.036,major_segments=20,minor_segments=8,location=(-.47,.60,1.53),rotation=(pi/2.3,0,0));o=bpy.context.object;o.name='Steering wheel';o.data.materials.append(black)
box('Steering hub',(-.47,.61,1.53),(.12,.08,.12),steel,.025)
# Pickup cargo bed open with dark liner and rear step.
box('Bed floor',(0,-1.42,.84),(1.98,2.03,.22),body,.055)
box('Bed liner',(0,-1.42,1.002),(1.66,1.85,.055),black,.014)
for i in range(-4,5):box('Liner rib',(i*.16,-1.42,1.035),(.04,1.80,.035),steel,.008)
for x in [-.94,.94]:
 box('Bed side',(x,-1.48,1.17),(.23,2.01,.54),body,.048)
 box('Bed rail',(x,-1.48,1.46),(.25,2.01,.075),gold,.018)
 box('Bed side stripe',(x*1.136,-1.43,1.13),(.035,1.59,.16),gold,.012)
 txt('Cargo label','R K  ·  BIOSEGURIDAD',(x*1.16,-1.48,1.13),.085,black,(pi/2,0,pi/2 if x>0 else -pi/2))
box('Bed front bulkhead',(0,-.43,1.23),(1.73,.12,.45),black,.03)
box('Tailgate',(0,-2.46,1.20),(1.92,.12,.54),body,.045)
box('Tailgate mustard panel',(0,-2.531,1.24),(1.40,.027,.31),gold,.018)
txt('Tailgate branding','RK  RAT KILLER',(0,-2.55,1.24),.14,black,(pi/2,0,0))
box('Rear bumper',(0,-2.60,.63),(2.04,.25,.23),steel,.045)
box('Rear step',(0,-2.72,.65),(.75,.24,.088),black,.022)
for x in [-.90,.90]:
 box('Tail lamp',(x,-2.55,1.20),(.18,.11,.35),red,.019)
 box('Reverse lamp',(x,-2.56,1.05),(.13,.095,.10),head,.012)
 box('Wheel mudguard',(x,-2.10,.34),(.29,.09,.56),black,.025)
# wheel root nodes at actual axles. Separate roots for animation.
for side,x in [('L',-1.01),('R',1.01)]:
 for axle,y in [('F',1.67),('B',-1.65)]:
  bpy.ops.object.empty_add(type='PLAIN_AXES',location=(x,y,.48));root=bpy.context.object;root.name='Wheel_'+axle+side
  cylinder('Tire',(0,0,0),.47,.30,black,(0,pi/2,0),root,24)
  outer=.155*(1 if x>0 else -1)
  cylinder('Wheel steel rim',(outer,0,0),.29,.045,steel,(0,pi/2,0),root,20)
  cylinder('Wheel hub',(outer*1.15,0,0),.115,.055,body,(0,pi/2,0),root,16)
  for i in range(5):
   a=i*2*pi/5;cylinder('Rim lug',(outer*1.26,.16*math.cos(a),.16*math.sin(a)),.033,.045,black,(0,pi/2,0),root,8)
  for i in range(12):
   a=i*pi/6;box('Tread',(0,.451*math.cos(a),.451*math.sin(a)),(.29,.08,.038),black,.004,(a-pi/2,0,0),root)
# roof lightbar, grille emblem, asymmetric details
box('Roof beacon base',(0,.34,2.21),(1.29,.28,.085),black,.025)
for x in [-.39,.39]:box('Amber beacon',(x,.34,2.29),(.51,.24,.12),amber,.035)
txt('Hood logo','RK',(0,1.78,1.344),.29,black,(0,0,pi))
txt('Front emblem','RK',(0,2.61,1.04),.11,white,(pi/2,0,pi))
# Merge opaque chassis meshes by material and each wheel's meshes by material.
# The four wheel pivots remain independent; the glass remains one separate mesh.
from collections import defaultdict
buckets=defaultdict(list)
for o in bpy.context.scene.objects:
 if o.type=='MESH':
  buckets[(o.parent.name if o.parent else 'Chassis',o.data.materials[0].name)].append(o)
for (group,material),objs in buckets.items():
 bpy.ops.object.select_all(action='DESELECT')
 for o in objs:
  bpy.context.view_layer.objects.active=o;o.select_set(True)
  for modifier in list(o.modifiers):
   bpy.ops.object.modifier_apply(modifier=modifier.name)
 for o in objs:o.select_set(True)
 bpy.context.view_layer.objects.active=objs[0]
 if len(objs)>1:bpy.ops.object.join()
 bpy.context.object.name=group+'_'+material.replace(' ','_')
# Export only original scene assets, no external textures or models.
bpy.ops.export_scene.gltf(filepath=os.path.abspath(out),export_format='GLB',export_yup=True,export_apply=True)
print('RK_PICKUP_EXPORTED',out)
