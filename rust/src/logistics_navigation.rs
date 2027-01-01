//! Native mission-local service graph, queue/lease ownership, physical slope
//! sampling and collision-aware helper motion. No change to existing house
//! geometry, graph sampling resolution or service reservation semantics.
use crate::{RKRustServiceGraph,scene_helpers::RKDoor};
use godot::classes::{CapsuleShape3D,CharacterBody3D,Engine,Node3D,PhysicsRayQueryParameters3D,PhysicsShapeQueryParameters3D};
use godot::obj::InstanceId;
use godot::prelude::*;
const CELL:f64=0.40;
const RADIUS:f32=0.24;
const HEIGHT:f32=1.52;
const WIDTH:i64=67;
const SAMPLES:i64=67*84;
const FLOOR:f32=-3.25;
const STAIRS_Z:f32=-6.95;
const X0:f32=5.05;
const X1:f32=9.0;
fn frame()->i64{Engine::singleton().get_physics_frames() as i64}
fn num(v:Variant)->f64{v.try_to::<f64>().or_else(|_|v.try_to::<i64>().map(|n|n as f64)).unwrap_or(0.)}
fn int(v:Variant)->i64{v.try_to::<i64>().unwrap_or_else(|_|num(v) as i64)}
fn key_value(d:&VarDictionary,k:impl godot::meta::AsArg<Variant>,fallback:i64)->i64{d.get(k).map_or(fallback,int)}
fn node(id:i64)->Option<Gd<Node3D>>{Gd::<Node3D>::try_from_instance_id(InstanceId::try_from_i64(id)?).ok().filter(|n|n.is_instance_valid())}
fn active(id:i64)->Option<Gd<Node3D>>{node(id).filter(|n|n.is_physics_processing())}
fn rid<T:GodotClass>(n:&Gd<T>)->i64{n.instance_id().to_i64()}
fn matches(node:&Option<Gd<Node3D>>,id:i64)->bool{node.as_ref().is_some_and(|n|rid(n)==id)}
fn slot(n:&Gd<Node3D>)->i64{int(n.get("slot"))}
fn keep_waiters(q:&mut Array<i64>,remove:i64,processing:bool){
    for i in (0..q.len()).rev(){let id=q.at(i);if id==remove||if processing{active(id).is_none()}else{node(id).is_none()}{q.remove(i);}}
}
fn gap(a:Vector3,b:Vector3)->f32{Vector2::new(a.x-b.x,a.z-b.z).length()}
fn flat(mut p:Vector3)->Vector3{p.y=0.;p}
fn block(r:&mut Gd<CharacterBody3D>,motion:Vector3)->bool{let tx=r.get_global_transform();r.test_move(tx,motion)}
fn cell(p:Vector3)->Vector2i{Vector2i::new((p.x as f64/CELL).round() as i32,(p.z as f64/CELL).round() as i32)}
fn lerp_angle(a:f32,b:f32,t:f32)->f32{a+((b-a+std::f32::consts::PI).rem_euclid(std::f32::consts::TAU)-std::f32::consts::PI)*t}
#[derive(Clone,Copy)]
struct Nearby{ id:i64, point:Vector3, distance:f32 }
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub struct RKLogisticsNavigation{
    #[var] stage:Option<Gd<Node3D>>,
    #[var] #[init(val=RKRustServiceGraph::new_gd())] graph:Gd<RKRustServiceGraph>,
    #[var] cells:VarDictionary,
    #[var] door_rids:Array<Rid>,
    #[var] prepared:bool,
    #[var] sample_index:i64,
    #[var] link_index:i64,
    #[var] keys:Array<Vector2i>,
    #[var] probe:Option<Gd<PhysicsShapeQueryParameters3D>>,
    #[var] parking_slots:Array<Vector3>,
    #[var] parking_nodes:VarDictionary,
    // Instance IDs are the native equivalent of weak references: resolve on
    // access and never retain a worker beyond its own node lifetime.
    #[var] stair_owner:i64,
    #[var] stair_queue:Array<i64>,
    #[var] stair_wait_count:i64,
    #[var] stair_timeout_count:i64,
    #[var] stair_last_move_frame:i64,
    #[var] #[init(val=Vector3::INF)] stair_last_position:Vector3,
    #[var] workers:Array<i64>,
    #[var] multi_workers:bool,
    #[var] crowd_waits:i64,
    #[var] load_owner:i64,
    #[var] load_queue:Array<i64>,
    #[var] peer_requests:VarDictionary,
    #[var] yield_until:VarDictionary,
    #[var] yield_vector:VarDictionary,
    #[var] basement_owner:i64,
    #[var] basement_entered:bool,
    #[var] indoor:VarDictionary,
    #[var] last_indoor:VarDictionary,
    #[var] indoor_release_frame:VarDictionary,
    #[var] worker_roles:VarDictionary,
}
impl RKLogisticsNavigation{
    fn house(&self)->Option<Gd<Node3D>>{self.stage.as_ref().filter(|h|h.is_instance_valid()).cloned()}
    fn basement(&self)->Option<Gd<Node3D>>{self.house()?.get("basement").try_to::<Gd<Node3D>>().ok().filter(|b|b.is_instance_valid())}
    fn doors(&self)->VarDictionary{self.house().map_or_else(VarDictionary::new,|h|h.get("doors").to::<VarDictionary>())}
    fn stair_surface(&self,x:f32)->Option<f32>{Some(num(self.basement()?.call("stair_surface",&[(x as f64).to_variant()])) as f32)}
    fn ray(&self,a:Vector3,b:Vector3)->VarDictionary{
        let Some(q)=PhysicsRayQueryParameters3D::create_ex(a,b).collision_mask(1).exclude(&self.door_rids).done() else{return VarDictionary::new();};
        self.house().and_then(|h|h.get_world_3d()).and_then(|w|w.get_direct_space_state()).map_or_else(VarDictionary::new,|mut s|s.intersect_ray(&q))
    }
    fn cell_ids(&self,key:Vector2i)->Array<i64>{self.cells.get(key).and_then(|v|v.try_to::<Array<i64>>().ok()).unwrap_or_default()}
    fn point(&self,id:i64)->Vector3{self.graph.bind().get_point_position(id)}
    fn disabled(&self,id:i64)->bool{self.graph.bind().is_point_disabled(id)}
    fn nearby(&self,p:Vector3,radius:f64,height:f64)->Vec<Nearby>{
        let mut result=Vec::new();let base=cell(p);let extent=(radius/CELL).ceil() as i32+1;
        for x in -extent..=extent{for z in -extent..=extent{for id in self.cell_ids(base+Vector2i::new(x,z)).iter_shared(){
            let candidate=self.point(id);
            if ((candidate.y-p.y).abs() as f64)>height{continue;}
            let distance=candidate.distance_to(p);
            if distance as f64>radius{continue;}
            result.push(Nearby{id,point:candidate,distance});
        }}}
        result.sort_by(|a,b|a.distance.total_cmp(&b.distance));result
    }
    fn travel_points(path:&PackedVector3Array,index:i64)->impl Iterator<Item=Vector3>+'_{
        path.as_slice().iter().skip(index.max(0) as usize).copied()
    }
}
#[godot_api]
impl RKLogisticsNavigation{
    #[func]
    pub(crate) fn configure(&mut self,house:Gd<Node3D>){self.stage=Some(house);}
    #[func]
    fn configure_parking(&mut self,mut truck:Gd<Node3D>){
        if !self.parking_slots.is_empty(){return;}
        for role in ["transport","collector","combat"]{for slot in 0_i64..3{
            self.parking_slots.push(truck.call("helper_parking_position",&[role.to_variant(),slot.to_variant()]).to::<Vector3>());
        }}
    }
    #[func]
    fn _parking_index(&self,p:Vector3)->i64{
        let mut best=0.96;let mut slot=-1;
        for (i,spot) in self.parking_slots.iter_shared().enumerate(){let dist=p.distance_to(spot);if dist<best{best=dist;slot=i as i64;}}
        slot
    }
    #[func]
    fn _prepare_parking_nodes(&mut self){
        if !self.parking_nodes.is_empty(){return;}
        for (i,spot) in self.parking_slots.iter_shared().enumerate(){
            let mut nearby=Array::<i64>::new();
            for item in self.nearby(spot,1.42,0.35){
                let p=item.point;
                if spot.x.abs()>1.{
                    if spot.x.signum()*(p.x-spot.x)> -0.95&&(p.z-spot.z).abs()<1.15{nearby.push(item.id);}
                }else if p.z>spot.z-0.85&&(p.x-spot.x).abs()<1.15{nearby.push(item.id);}
            }
            self.parking_nodes.set(i as i64,&nearby);
        }
    }
    #[func]
    fn indoors(&self,p:Vector3)->bool{p.y< -0.8||(p.z<5.7&&p.x.abs()<11.)}
    #[func]
    fn indoor_owner(&mut self,role:GString)->Option<Gd<Node3D>>{
        let owner=active(key_value(&self.indoor,&role,0));if owner.is_none(){self.indoor.remove(&role);}owner
    }
    #[func]
    fn active_indoor_count(&mut self)->i64{["transport","collector","combat"].into_iter().filter(|r|self.indoor_owner((*r).into()).is_some()).count() as i64}
    #[func]
    fn dispatch_available(&mut self,worker:Gd<Node3D>,role:GString,goal:Vector3)->bool{
        if !self.multi_workers||!self.indoors(goal){return true;}
        let owner=self.indoor_owner(role.clone());if matches(&owner,rid(&worker)){return true;}
        if owner.is_some()||self.active_indoor_count()>=2{return false;}
        if self.last_indoor.contains_key(&role)&&frame()-key_value(&self.indoor_release_frame,&role,-1000)<90{
            let last=key_value(&self.last_indoor,&role,0);let mut preferred=-1;
            for i in 1..4{
                let wanted=(last+i)%3;
                for id in self.workers.iter_shared(){
                    if let Some(peer)=active(id){
                        let tag=self.worker_roles.get_or_nil(id).try_to::<GString>().unwrap_or_default();
                        if slot(&peer)==wanted&&tag==role{preferred=wanted;break;}
                    }
                }
                if preferred>=0{break;}
            }
            if preferred>=0&&slot(&worker)!=preferred{return false;}
        }
        true
    }
    #[func]
    fn reserve_dispatch(&mut self,worker:Gd<Node3D>,role:GString,goal:Vector3)->bool{
        if !self.dispatch_available(worker.clone(),role.clone(),goal){return false;}
        if self.multi_workers&&self.indoors(goal){self.indoor.set(&role,rid(&worker));}true
    }
    #[func]
    fn release_dispatch(&mut self,worker:Gd<Node3D>,role:GString){
        if !matches(&self.indoor_owner(role.clone()),rid(&worker)){return;}
        self.indoor.remove(&role);self.last_indoor.set(&role,slot(&worker));self.indoor_release_frame.set(&role,frame());
    }
    #[func]
    fn maintain_dispatch(&mut self,worker:Gd<Node3D>,role:GString,path:PackedVector3Array,index:i64){
        if !self.multi_workers||!matches(&self.indoor_owner(role.clone()),rid(&worker))||self.indoors(worker.get_global_position()){return;}
        if Self::travel_points(&path,index).any(|p|self.indoors(p)){return;}
        self.release_dispatch(worker,role);
    }
    #[func]
    fn expedition_owner(&mut self)->Option<Gd<Node3D>>{
        let owner=active(self.basement_owner);if owner.is_none(){self.basement_owner=0;self.basement_entered=false;}owner
    }
    #[func]
    fn basement_available(&mut self,worker:Gd<Node3D>,goal:Vector3)->bool{
        if !self.multi_workers||goal.y> -0.8||worker.get_global_position().y< -1.60{return true;}
        let owner=self.expedition_owner();owner.is_none()||matches(&owner,rid(&worker))
    }
    #[func]
    fn reserve_basement(&mut self,worker:Gd<Node3D>,goal:Vector3)->bool{
        if !self.basement_available(worker.clone(),goal){return false;}
        if self.multi_workers&&goal.y< -0.8&&worker.get_global_position().y>= -1.60&&!matches(&self.expedition_owner(),rid(&worker)){self.basement_owner=rid(&worker);self.basement_entered=false;}
        true
    }
    #[func]
    fn release_basement(&mut self,worker:Gd<Node3D>){
        if matches(&self.expedition_owner(),rid(&worker)){self.basement_owner=0;self.basement_entered=false;}
    }
    #[func]
    fn maintain_basement(&mut self,worker:Gd<Node3D>,path:PackedVector3Array,index:i64){
        if !self.multi_workers||!matches(&self.expedition_owner(),rid(&worker)){return;}
        let p=worker.get_global_position();
        if p.y< -1.60{self.basement_entered=true;}
        if self.basement_entered&&p.y> -0.30&&!self._service_zone(p){self.release_basement(worker);return;}
        if !self.basement_entered&&p.y> -0.30&&!self._service_zone(p)&&!Self::travel_points(&path,index).any(|p|p.y< -1.60){self.release_basement(worker);}
    }
    #[func]
    fn retreat_upstairs(&mut self,worker:Gd<Node3D>)->PackedVector3Array{
        let p=worker.get_global_position();if !self.multi_workers||p.y>= -1.60{return PackedVector3Array::new();}
        self.route(p,Vector3::new(0.,0.,8.7),true,false)
    }
    #[func]
    fn _load_worker(&mut self)->Option<Gd<Node3D>>{let owner=active(self.load_owner);if owner.is_none(){self.load_owner=0;}owner}
    #[func]
    fn release_load(&mut self,robot:Gd<Node3D>){
        keep_waiters(&mut self.load_queue,rid(&robot),false);
        if matches(&self._load_worker(),rid(&robot)){self.load_owner=0;}
    }
    #[func]
    fn loading_wait(&mut self,robot:Gd<Node3D>,mut truck:Gd<Node3D>,working:bool)->bool{
        if !self.multi_workers{return false;}
        if !working||robot.get_global_position().distance_to(truck.call("load_position",&[]).to::<Vector3>())>3.{self.release_load(robot);return false;}
        let id=rid(&robot);if matches(&self._load_worker(),id){return false;}
        keep_waiters(&mut self.load_queue,0,true);
        if !self.load_queue.contains(id){self.load_queue.push(id);}
        if self._load_worker().is_none()&&self.load_queue.front()==Some(id){self.load_owner=id;self.load_queue.remove(0);return false;}
        true
    }
    #[func]
    fn _waiting_motion(&self,robot:Gd<CharacterBody3D>,owner:Option<Gd<Node3D>>,stairs:bool)->Vector3{
        let Some(owner)=owner.filter(|n|n.is_instance_valid()) else{return Vector3::ZERO;};
        let p=robot.get_global_position();
        if stairs&&self.on_ramp(p){return Vector3::ZERO;}
        let goal=if stairs{
            let upper_door=p.y> -0.4&&p.x<1.65&&p.x>0.&&(p.z-STAIRS_Z).abs()<0.85;
            if !self._service_zone(p)&&!upper_door&&gap(p,owner.get_global_position())>1.45{return Vector3::ZERO;}
            if p.y<FLOOR+0.5{Vector3::new(7.9,p.y,if p.z>=STAIRS_Z{-4.9}else{-8.})}
            else if p.x<1.65{Vector3::new(0.60,p.y,if p.z>=STAIRS_Z{-5.25}else{-8.15})}
            else{Vector3::new(2.25,p.y,if p.z>=STAIRS_Z{-5.65}else{-7.8})}
        }else{
            if gap(p,owner.get_global_position())>1.8{return Vector3::ZERO;}
            Vector3::new(-3.8,p.y,if p.z<17.{14.6}else{19.})
        };
        let offset=flat(goal-p);if offset.length()<0.16{Vector3::ZERO}else{offset.normalized_or_zero()*1.1}
    }
    #[func]
    fn register_worker(&mut self,robot:Gd<CharacterBody3D>,slot:i64,role:GString){
        let id=rid(&robot);self.workers.push(id);self.worker_roles.set(id,&role);
        if slot>0{self.multi_workers=true;}
        if self.multi_workers{
            for i in self.workers.iter_shared(){if let Some(mut peer)=node(i).and_then(|n|n.try_cast::<CharacterBody3D>().ok()){
                let layer=peer.get_collision_layer()|128;let mask=peer.get_collision_mask()|128;peer.set_collision_layer(layer);peer.set_collision_mask(mask);
            }}
        }
    }
    #[func]
    fn _crowd_peers(&self,robot:Gd<CharacterBody3D>)->Array<Gd<CharacterBody3D>>{
        let mut result=Array::new();let p=robot.get_global_position();let id=rid(&robot);
        for i in self.workers.iter_shared(){if i==id{continue;}
            let Some(other)=active(i).and_then(|n|n.try_cast::<CharacterBody3D>().ok()) else{continue;};
            let q=other.get_global_position();if (q.y-p.y).abs()>0.65||q.distance_to(p)>1.80{continue;}result.push(&other);
        }
        result
    }
    #[func]
    fn _horizontal_gap(&self,a:Vector3,b:Vector3)->f64{gap(a,b) as f64}
    #[func]
    fn peer_motion(&mut self,mut robot:Gd<CharacterBody3D>,request:Vector3,delta:f64,#[opt(default=false)] waiting:bool)->Vector3{
        if !self.multi_workers{return request;}
        let p=robot.get_global_position();let mut flat_motion=flat(request);
        let peers=self._crowd_peers(robot.clone());let owner=self._owner();let robot_id=rid(&robot);
        self.peer_requests.set(robot_id,flat_motion);
        let mut staging=Vector3::ZERO;
        if owner.is_some()&&!matches(&owner,robot_id)&&!self.on_ramp(p){
            let lower_end=p.y<FLOOR+0.45&&p.x>8.18&&(p.z-STAIRS_Z).abs()<1.75;
            let upper_end=p.y> -0.40&&p.x>0.25&&p.x<5.05&&(p.z-STAIRS_Z).abs()<1.12;
            if lower_end||upper_end{staging=self._waiting_motion(robot.clone(),owner.clone(),true);}
            if staging.length_squared()>0.001{
                flat_motion=staging;
                if block(&mut robot,flat_motion.normalized_or_zero()*0.30){
                    for angle in [0.60,-0.60,1.15,-1.15]{let side=flat_motion.rotated(Vector3::UP,angle);if !block(&mut robot,side.normalized_or_zero()*0.30){flat_motion=side;break;}}
                }
            }
        }
        if peers.is_empty(){return Vector3::new(flat_motion.x,request.y,flat_motion.z);}
        if waiting&&flat_motion.length_squared()<0.001{
            staging=self._waiting_motion(robot.clone(),owner.clone(),true);
            if staging.length_squared()<0.001{let load=self._load_worker();staging=self._waiting_motion(robot.clone(),load,false);}
            flat_motion=staging;
        }
        if flat_motion.length_squared()<0.001{return request;}
        let dt=delta.max(0.001) as f32;let speed=flat_motion.length();let mut original=flat_motion.normalized_or_zero();let f=frame();
        if !self.on_ramp(p)&&staging.length_squared()<0.001{
            if key_value(&self.yield_until,robot_id,0)>f{
                let preferred=self.yield_vector.get_or_nil(robot_id).to::<Vector3>();if !block(&mut robot,preferred*0.26){original=preferred;}
            }else{
                for peer in peers.iter_shared(){
                    let peer_id=rid(&peer);
                    if matches(&owner,peer_id)||(!matches(&owner,robot_id)&&peer_id<robot_id){
                        let peer_request=self.peer_requests.get_or_nil(peer_id).try_to::<Vector3>().unwrap_or(Vector3::ZERO);
                        let away=flat(p-peer.get_global_position());let dir=away.normalized_or_zero();
                        if away.length()>0.001&&away.length()<1.12&&original.dot(dir)< -0.10&&peer_request.length_squared()>0.03&&peer_request.normalized_or_zero().dot(dir)>0.10{
                            for angle in [0.,0.70,-0.70,1.4,-1.4]{
                                let y=dir.rotated(Vector3::UP,angle);
                                if !block(&mut robot,y*0.35){self.yield_until.set(robot_id,f+24);self.yield_vector.set(robot_id,y);original=y;break;}
                            }
                            break;
                        }
                    }
                }
            }
        }
        flat_motion=original*speed;
        let close=peers.iter_shared().any(|peer|{
            let q=peer.get_global_position();let old=gap(p,q);let next=gap(p+flat_motion*dt,q);
            (next<old-0.0001&&old<1.12)||(old<0.79&&next<old+0.001)
        });
        if !close{return Vector3::new(original.x*speed,request.y,original.z*speed);}
        let mut best=Vector3::ZERO;let mut score_best=f32::NEG_INFINITY;
        let angles:&[f32]=if self.on_ramp(p){&[0.]}else{&[0.,0.48,-0.48,0.95,-0.95,1.44,-1.44,2.15,-2.15]};
        for &angle in angles{
            let vector=original.rotated(Vector3::UP,angle);let step=vector*speed;let candidate=p+step*dt;
            let mut clearance=f32::INFINITY;let mut gain=0.;let mut legal=true;
            for peer in peers.iter_shared(){let q=peer.get_global_position();let old=gap(p,q);let next=gap(candidate,q);
                if next<0.79&&next<old-0.0001{legal=false;break;}
                clearance=clearance.min(next);if old<1.35{gain+=next-old;}
            }
            if !legal||(angle.abs()>0.01&&block(&mut robot,vector*0.30)){continue;}
            let score=angle.cos()*0.75+clearance.min(1.5)*0.28+gain/dt*0.16+if angle>0.{0.035}else{0.};
            if score>score_best{score_best=score;best=step;}
        }
        if best.length_squared()<0.001{self.crowd_waits+=1;}
        Vector3::new(best.x,request.y,best.z)
    }
    #[func]
    fn _allowed(&self,x:f64,z:f64)->bool{if z>12.5{z<20.55&&x.abs()<(if z<13.55{1.12}else{5.7})}else{x.abs()<13.2&&z> -12.65}}
    #[func]
    fn _support(&self,x:f64,z:f64,high:f64,low:f64)->Vector3{
        let hit=self.ray(Vector3::new(x as f32,high as f32,z as f32),Vector3::new(x as f32,low as f32,z as f32));
        if hit.is_empty()||hit.get_or_nil("normal").to::<Vector3>().y<0.55{Vector3::INF}else{hit.get_or_nil("position").to::<Vector3>()+Vector3::UP*0.035}
    }
    #[func]
    fn _door_clear(&self,p:Vector3)->bool{
        if p.y< -0.4{return true;}
        for (_,v) in self.doors().iter_shared(){let door=v.to::<Gd<RKDoor>>();
            let angle=(num(door.get("closed_y"))+num(door.get("swing"))) as f32;
            let local=Basis::from_axis_angle(Vector3::UP,angle).inverse()*(p-door.get_global_position());
            if local.x>= -RADIUS&&local.x<=num(door.get("leaf_width")) as f32+RADIUS&&local.z.abs()<0.06+RADIUS{return false;}
        }
        true
    }
    #[func]
    fn on_ramp(&self,p:Vector3)->bool{
        p.x>=X0-0.015&&p.x<=X1+0.015&&(p.z-STAIRS_Z).abs()<0.74&&p.y>FLOOR+0.10&&self.stair_surface(p.x).is_some_and(|y|(p.y-y).abs()<0.13)
    }
    #[func]
    fn _ramp_center(&self,p:Vector3)->bool{(p.z-STAIRS_Z).abs()<0.20}
    #[func]
    fn _stair_connection(&self,a:Vector3,b:Vector3)->bool{
        let ar=self.on_ramp(a);let br=self.on_ramp(b);
        if !ar&&!br{return true;}
        if ar&&br{return self._ramp_center(a)&&self._ramp_center(b)&&(a.z-b.z).abs()<0.02;}
        let (slope,landing)=if ar{(a,b)}else{(b,a)};
        if !self._ramp_center(slope)||(landing.z-slope.z).abs()>0.28{return false;}
        if landing.x<X0&&slope.x<X0+0.44&&landing.y> -0.25{return true;}
        if landing.x>X1&&slope.x>X1-0.44&&(landing.y-FLOOR).abs()<0.20{return true;}
        false
    }
    #[func]
    fn _source_connection(&self,a:Vector3,b:Vector3)->bool{
        let ar=self.on_ramp(a);let br=self.on_ramp(b);if ar&&br{return self._ramp_center(b)&&(a.z-b.z).abs()<0.58;}
        if ar||br{return self._stair_connection(a,b);}true
    }
    #[func]
    fn in_stair_lane(&self,p:Vector3)->bool{
        if self.basement().is_none(){return false;}
        if self.on_ramp(p){return true;}
        if p.y> -0.38&&p.x>=X0-0.78&&p.x<=X0+0.22&&(p.z-STAIRS_Z).abs()<0.68{return true;}
        p.y<FLOOR+0.40&&p.x>=X1-0.18&&p.x<=X1+0.62&&(p.z-STAIRS_Z).abs()<0.85
    }
    #[func]
    fn _service_zone(&self,p:Vector3)->bool{
        if self.on_ramp(p){return true;}
        (p.y> -0.40&&p.x>2.75&&p.x<5.2&&(p.z-STAIRS_Z).abs()<1.10)||(p.y<FLOOR+0.45&&p.x>8.18&&(p.z-STAIRS_Z).abs()<1.75)
    }
    #[func]
    fn _approaching_stair(&self,p:Vector3,path:PackedVector3Array,index:i64)->bool{
        if self.in_stair_lane(p)||(self.multi_workers&&self._service_zone(p)){return true;}
        if path.is_empty()||index<0||index as usize>=path.len(){return false;}
        let mut distance=0.;let mut previous=p;
        for q in Self::travel_points(&path,index).take(7){
            distance+=previous.distance_to(q);
            if distance>(if self.multi_workers{2.75}else{1.75}){return false;}
            if self.on_ramp(q)||(self.multi_workers&&self._service_zone(q)){return true;}
            previous=q;
        }
        false
    }
    #[func]
    fn _owner(&mut self)->Option<Gd<Node3D>>{
        let Some(owner)=active(self.stair_owner) else{self.stair_owner=0;return None;};let p=owner.get_global_position();let f=frame();
        if !self.stair_last_position.is_finite()||p.distance_to(self.stair_last_position)>0.04{self.stair_last_position=p;self.stair_last_move_frame=f;}
        if !self.on_ramp(p)&&f-self.stair_last_move_frame>240{self.stair_owner=0;self.stair_timeout_count+=1;return None;}
        Some(owner)
    }
    #[func]
    fn release_stair(&mut self,robot:Gd<Node3D>){self._erase_waiter(robot.clone());if self.stair_owner==rid(&robot){self.stair_owner=0;}}
    #[func]
    fn _claim_stair(&mut self,robot:Gd<Node3D>){self.stair_owner=rid(&robot);self.stair_last_position=robot.get_global_position();self.stair_last_move_frame=frame();self._erase_waiter(robot);}
    #[func]
    fn _erase_waiter(&mut self,robot:Gd<Node3D>){keep_waiters(&mut self.stair_queue,rid(&robot),true);}
    #[func]
    fn stair_wait(&mut self,robot:Gd<CharacterBody3D>,path:PackedVector3Array,index:i64)->bool{
        let p=robot.get_global_position();let nearby=self._approaching_stair(p,path,index);
        let owner=self._owner();let id=rid(&robot);let node: Gd<Node3D>=robot.clone().upcast();
        if matches(&owner,id){self._erase_waiter(node);if !nearby{self.stair_owner=0;}return false;}
        if !nearby{self._erase_waiter(node);return false;}
        keep_waiters(&mut self.stair_queue,0,true);
        if !self.stair_queue.contains(id){self.stair_queue.push(id);}
        if owner.is_none()&&(self.on_ramp(p)||self.stair_queue.front()==Some(id)){self._claim_stair(node);return false;}
        self.stair_wait_count+=1;true
    }
    #[func]
    fn _exit_path(&mut self,p:Vector3,upstairs:bool)->PackedVector3Array{
        let goal=if self.multi_workers{if upstairs{Vector3::new(2.4,0.035,-6.8)}else{Vector3::new(8.,FLOOR+0.035,if p.z>=STAIRS_Z{-4.9}else{-8.})}}
            else if upstairs{Vector3::new(3.6,0.035,-6.8)}else{Vector3::new(9.2,FLOOR+0.035,if p.z>=STAIRS_Z{-5.2}else{-8.})};
        self.route(p,goal,true,false)
    }
    #[func]
    fn idle_stair_exit(&mut self,robot:Gd<CharacterBody3D>)->PackedVector3Array{
        let p=robot.get_global_position();
        if !self.prepared||!(self.in_stair_lane(p)||(self.multi_workers&&self._service_zone(p)))||!matches(&self._owner(),rid(&robot)){return PackedVector3Array::new();}
        self._exit_path(p,p.y>FLOOR*0.5)
    }
    #[func]
    fn retreat_stair(&mut self,robot:Gd<CharacterBody3D>,next:Vector3)->PackedVector3Array{
        let p=robot.get_global_position();
        if !self.prepared||!self.in_stair_lane(p)||!matches(&self._owner(),rid(&robot)){return PackedVector3Array::new();}
        let upstairs=if next.is_finite()&&(next.x-p.x).abs()>0.05{next.x>=p.x}else{p.y>FLOOR*0.5};
        self._exit_path(p,upstairs)
    }
    #[func]
    fn face_step(&self,mut robot:Gd<CharacterBody3D>,next:Vector3,delta:f64){
        let v=flat(next-robot.get_global_position());if v.length_squared()<0.001{return;}
        let mut rotation=robot.get_rotation();
        rotation.y=if self.on_ramp(next)&&v.x.abs()>0.035{(-v.x).atan2(0.)}else{lerp_angle(rotation.y,(-v.x).atan2(-v.z),(delta*15.).min(1.) as f32)};
        robot.set_rotation(rotation);
    }
    #[func]
    fn visual_layer(&self,p:Vector3)->i64{if self.on_ramp(p){3}else if p.y< -1.6{2}else{1}}
    #[func]
    fn align_robot_art(&self,robot:Gd<CharacterBody3D>,art:Option<Gd<Node3D>>,delta:f64){
        let Some(mut art)=art.filter(|a|a.is_instance_valid()) else{return;};
        let mut target=Basis::IDENTITY;
        if robot.is_on_floor()&&self.on_ramp(robot.get_global_position()){
            let up=(robot.get_global_basis().inverse()*robot.get_floor_normal()).normalized_or_zero();
            if up.y>0.55{
                let z=(Vector3::BACK-up*Vector3::BACK.dot(up)).normalized_or_zero();
                target=Basis::from_cols(up.cross(z).normalized_or_zero(),up,z);
            }
        }
        let basis=art.get_basis().orthonormalized().slerp(&target,(delta*11.).min(1.) as f32);art.set_basis(basis);
    }
    #[func]
    fn _add_sample(&mut self,key:Vector2i,p:Vector3,mut q:Gd<PhysicsShapeQueryParameters3D>){
        if !p.is_finite()||!self._door_clear(p)||self.on_ramp(p)&&!self._ramp_center(p){return;}
        for i in self.cell_ids(key).iter_shared(){if (self.point(i).y-p.y).abs()<0.13{return;}}
        q.set_transform(Transform3D::new(Basis::IDENTITY,p+Vector3::UP*(HEIGHT*0.5+0.09)));
        let blocked=self.house().and_then(|h|h.get_world_3d()).and_then(|w|w.get_direct_space_state()).is_none_or(|mut s|!s.intersect_shape_ex(&q).max_results(1).done().is_empty());
        if blocked{return;}
        let id={let mut graph=self.graph.bind_mut();let id=graph.get_available_point_id();graph.add_point(id,p);id};
        let mut list=self.cell_ids(key);list.push(id);self.cells.set(key,&list);
    }
    #[func]
    fn prepare_step(&mut self,#[opt(default=128)] budget:i64)->bool{
        if self.prepared{return true;}
        if self.probe.is_none(){
            for (_,v) in self.doors().iter_shared(){self.door_rids.push(v.to::<Gd<RKDoor>>().get_rid());}
            let mut capsule=CapsuleShape3D::new_gd();capsule.set_radius(RADIUS);capsule.set_height(HEIGHT);
            let mut probe=PhysicsShapeQueryParameters3D::new_gd();probe.set_shape(&capsule);probe.set_collision_mask(1);probe.set_exclude(&self.door_rids);self.probe=Some(probe);
        }
        let probe=self.probe.clone().unwrap();
        if self.sample_index<SAMPLES{
            let end=(self.sample_index+budget).min(SAMPLES);
            while self.sample_index<end{
                let x=self.sample_index%WIDTH-33;let z=self.sample_index/WIDTH-32;self.sample_index+=1;
                let px=x as f64*CELL;let pz=z as f64*CELL;let key=Vector2i::new(x as i32,z as i32);
                if !self._allowed(px,pz){continue;}
                self._add_sample(key,self._support(px,pz,0.27,-0.44),probe.clone());
                let lower=Vector2::new(px as f32,pz as f32);
                if self.basement().is_some()&&Rect2::new(Vector2::new(0.10,-8.55),Vector2::new(10.05,13.95)).grow(-0.31).contains_point(lower){
                    self._add_sample(key,self._support(px,pz,-2.92,-3.36),probe.clone());
                    if (pz-STAIRS_Z as f64).abs()<0.49&&px>=X0 as f64-0.25&&px<=X1 as f64+0.40{
                        if let Some(y)=self.stair_surface(px as f32){self._add_sample(key,self._support(px,pz,y as f64+0.19,y as f64-0.23),probe.clone());}
                    }
                }
            }
            if self.sample_index==SAMPLES{self.keys=self.cells.keys_array().iter_shared().map(|v|v.to::<Vector2i>()).collect();}
            return false;
        }
        let end=(self.link_index+budget).min(self.keys.len() as i64);
        while self.link_index<end{
            let key=self.keys.at(self.link_index as usize);self.link_index+=1;
            for step in [Vector2i::RIGHT,Vector2i::DOWN]{
                for a in self.cell_ids(key).iter_shared(){let pa=self.point(a);
                    for b in self.cell_ids(key+step).iter_shared(){let pb=self.point(b);
                        if (pa.y-pb.y).abs()>0.40||!self._stair_connection(pa,pb){continue;}
                        if self.ray(pa+Vector3::UP*0.73,pb+Vector3::UP*0.73).is_empty(){self.graph.bind_mut().connect_points(a,b);}
                    }
                }
            }
        }
        self.prepared=self.link_index>=self.keys.len() as i64;self.prepared
    }
    #[func]
    fn _nearby(&self,p:Vector3,radius:f64,height:f64)->Array<VarDictionary>{
        self.nearby(p,radius,height).into_iter().map(|n|{let mut d=VarDictionary::new();d.set("id",n.id);d.set("point",n.point);d.set("distance",n.distance as f64);d}).collect()
    }
    #[func]
    fn route(&mut self,from:Vector3,to:Vector3,#[opt(default=false)] cargo_target:bool,#[opt(default=false)] parking_goal:bool)->PackedVector3Array{
        if !self.prepared{return PackedVector3Array::new();}
        self._prepare_parking_nodes();let source=self._parking_index(from);let goal=if parking_goal{self._parking_index(to)}else{-1};
        let mut disabled=Vec::new();
        for (k,v) in self.parking_nodes.iter_shared(){
            let i=int(k);if i==source||i==goal{continue;}
            for id in v.to::<Array<i64>>().iter_shared(){if !self.disabled(id){self.graph.bind_mut().set_point_disabled(id,true);disabled.push(id);}}
        }
        let result=self._route(from,to,cargo_target);
        for id in disabled{self.graph.bind_mut().set_point_disabled(id,false);}
        result
    }
    #[func]
    fn _route(&self,from:Vector3,to:Vector3,#[opt(default=false)] cargo_target:bool)->PackedVector3Array{
        if !self.prepared{return PackedVector3Array::new();}
        let sources=self.nearby(from,0.86,0.55);let goals=self.nearby(to,if self._parking_index(to)>=0{1.27}else{1.14},if cargo_target{0.50}else{1.});
        for src in sources.into_iter().take(8){
            if self.disabled(src.id)||!self._source_connection(from,src.point)||!self.ray(from+Vector3::UP*0.60,src.point+Vector3::UP*0.60).is_empty(){continue;}
            for dst in goals.iter().take(16){
                if self.disabled(dst.id){continue;}
                if !cargo_target&&!self.ray(dst.point+Vector3::UP*0.50,to+Vector3::UP*0.23).is_empty(){continue;}
                let path=self.graph.bind().get_point_path(src.id,dst.id);
                if !path.is_empty(){return path;}
            }
        }
        PackedVector3Array::new()
    }
    #[func]
    fn parking_route(&mut self,from:Vector3,mut truck:Gd<Node3D>,role:GString,#[opt(default=0)] slot:i64)->PackedVector3Array{
        let goal=truck.call("helper_parking_position",&[role.to_variant(),slot.to_variant()]).to::<Vector3>();
        let approach=goal+if goal.x.abs()>1.{Vector3::new(-goal.x.signum()*1.2,0.,0.)}else{Vector3::new(3.6,0.,0.)};
        let mut route_to=self.route(from,approach,true,false);
        let Some(last)=route_to.as_slice().last().copied() else{return PackedVector3Array::new();};
        if last.distance_to(approach)>0.18{return PackedVector3Array::new();}
        let route_end=self.route(last,goal,true,true);
        if route_end.as_slice().last().is_none_or(|p|p.distance_to(goal)>0.18){return PackedVector3Array::new();}
        for point in route_end.as_slice().iter().skip(1){route_to.push(*point);}
        route_to
    }
}
