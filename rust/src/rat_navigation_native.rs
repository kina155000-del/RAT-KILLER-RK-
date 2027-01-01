//! Native rodent floor cache, physical passage alignment and cross-floor routes.
//! All geometry stays authored in RKHouse and RKBasement; route selection uses
//! the existing native grid and real collision/clearance checks.
use crate::{RKRustNavGrid, scene_helpers::RKDoor};
use godot::classes::Node3D;
use godot::builtin::AnyArray;
use godot::prelude::*;
const CELL:f64=0.40;
const FLOOR:f32=-3.25;
const STAIR_Z:f32=-6.95;
const UPPER:Vector3=Vector3::new(4.4,0.,STAIR_Z);
const LOWER:Vector3=Vector3::new(9.5,FLOOR,STAIR_Z);
const APPROACH:Vector3=Vector3::new(9.5,FLOOR,-5.55);
fn region()->Rect2i{Rect2i::new(Vector2i::new(-33,-31),Vector2i::new(67,63))}
fn point(id:Vector2i)->Vector3{Vector3::new((id.x as f64*CELL) as f32,0.,(id.y as f64*CELL) as f32)}
fn id(p:Vector3)->Vector2i{Vector2i::new((p.x as f64/CELL).round() as i32,(p.z as f64/CELL).round() as i32)}
fn boolv(v:Variant)->bool{v.try_to::<bool>().unwrap_or(false)}
fn num(v:Variant)->f64{v.try_to::<f64>().or_else(|_|v.try_to::<i64>().map(|n|n as f64)).unwrap_or(0.)}
fn arr(h:&Gd<Node3D>,key:&str)->AnyArray{h.get(key).to::<AnyArray>()}
fn p(d:&VarDictionary,k:&str)->Vector3{d.get_or_nil(k).to::<Vector3>()}
fn f(d:&VarDictionary,k:&str)->f64{num(d.get_or_nil(k))}
fn near(a:Vector3,b:Vector3,e:f32)->bool{a.distance_to(b)<e}
fn mark(grid:&mut RKRustNavGrid,r:Rect2){
    let lo=Vector2i::new((r.position.x as f64/CELL).ceil() as i32,(r.position.y as f64/CELL).ceil() as i32);
    let end=r.position+r.size;
    let hi=Vector2i::new((end.x as f64/CELL).floor() as i32,(end.y as f64/CELL).floor() as i32);
    let r=region();let end=r.position+r.size-Vector2i::ONE;grid.mark_bounds(Vector2i::new(lo.x.max(r.position.x),lo.y.max(r.position.y)),Vector2i::new(hi.x.min(end.x),hi.y.min(end.y)));
}
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub struct RKRatNavigation{
    #[var] house:Option<Gd<Node3D>>,
    #[var] grids:VarDictionary,
    #[var] signature:GString,
}
#[godot_api]
impl RKRatNavigation{
    #[func]
    fn configure(&mut self,stage:Gd<Node3D>){self.house=Some(stage);self.grids.clear();self.signature=GString::new();}
    fn stage(&self)->Option<Gd<Node3D>>{self.house.as_ref().filter(|h|h.is_instance_valid()).cloned()}
    fn basement(&self)->Option<Gd<Node3D>>{self.stage()?.get("basement").try_to::<Gd<Node3D>>().ok().filter(|b|b.is_instance_valid())}
    fn doors(&self)->VarDictionary{self.stage().map_or_else(VarDictionary::new,|h|h.get("doors").to::<VarDictionary>())}
    #[func]
    fn _door_signature(&self)->GString{
        let mut value=String::new();
        for (_,door) in self.doors().iter_shared(){let d=door.to::<Gd<RKDoor>>();value.push(if boolv(d.get("target_open")){'1'}else{'0'});}
        GString::from(&value)
    }
    #[func]
    fn _point(&self,idx:Vector2i)->Vector3{point(idx)}
    #[func]
    fn _id(&self,position:Vector3)->Vector2i{id(position)}
    #[func]
    fn _mark(&self,mut grid:Gd<RKRustNavGrid>,r:Rect2){mark(&mut grid.bind_mut(),r);}
    #[func]
    fn grid_for(&mut self,rodent_size:f64)->Gd<RKRustNavGrid>{
        let now=self._door_signature();
        if now!=self.signature{self.signature=now;self.grids.clear();}
        let key=(rodent_size*100.).round() as i64;
        if let Some(value)=self.grids.get(key){return value.to::<Gd<RKRustNavGrid>>();}
        let mut grid=RKRustNavGrid::new_gd();
        {
            let mut inner=grid.bind_mut();inner.configure(region());
            let radius=(0.30*rodent_size) as f32;
            let height=0.455*rodent_size;
            if self.basement().is_some(){mark(&mut inner,Rect2::new(Vector2::new(5.,-7.72),Vector2::new(4.58,1.54)).grow(radius));}
            if let Some(h)=self.stage(){
                for v in arr(&h,"rat_obstacles").iter_shared(){
                    let d=v.to::<VarDictionary>();
                    if f(&d,"bottom")>=height+0.015 || f(&d,"top")<0.015{continue;}
                    mark(&mut inner,d.get_or_nil("rect").to::<Rect2>().grow(radius));
                }
            }
            for (_,v) in self.doors().iter_shared(){
                let door=v.to::<Gd<RKDoor>>();
                let closed=num(door.get("closed_y"));
                let swing=if boolv(door.get("target_open")){num(door.get("swing"))}else{0.};
                let basis=Basis::from_axis_angle(Vector3::UP,(closed+swing) as f32);
                let hinge=door.get_global_position();
                let tip=hinge+basis*Vector3::new(num(door.get("leaf_width")) as f32,0.,0.);
                let begin=Vector2::new(hinge.x.min(tip.x),hinge.z.min(tip.z));
                let end=Vector2::new(hinge.x.max(tip.x),hinge.z.max(tip.z));
                mark(&mut inner,Rect2::new(begin,end-begin).grow(radius+0.06));
            }
        }
        self.grids.set(key,&grid);
        grid
    }
    #[func]
    fn segment_clear(&self,a:Vector3,b:Vector3,size:f64,#[opt(default=false)] predict:bool)->bool{
        let Some(mut h)=self.stage() else{return false;};
        let n=((a.distance_to(b) as f64/0.14).ceil() as i64).max(1);
        for i in 1..=n{
            if !boolv(h.call("rat_clear_at",&[a.lerp(b,i as f32/n as f32).to_variant(),size.to_variant(),predict.to_variant()])){return false;}
        }
        true
    }
    fn nearest(&self,grid:&RKRustNavGrid,p:Vector3,size:f64)->Option<Vector2i>{
        let base=id(p);let mut closest=None;let mut best=f32::INFINITY;
        for dy in -2..=2{for dx in -2..=2{
            let key=base+Vector2i::new(dx,dy);
            if !region().contains_point(key)||grid.is_point_solid(key){continue;}
            let wp=point(key);let score=wp.distance_squared_to(p);
            if score<best && self.segment_clear(p,wp,size,true){best=score;closest=Some(key);}
        }}
        closest
    }
    #[func]
    fn _nearest(&self,grid:Gd<RKRustNavGrid>,p:Vector3,size:f64)->Variant{
        self.nearest(&grid.bind(),p,size).map_or(Variant::nil(),|v|v.to_variant())
    }
    #[func]
    fn portal(&self,lower:bool)->Vector3{if lower{LOWER}else{UPPER}}
    #[func]
    fn other_floor_goal(&self,lower:bool)->Vector3{if lower{Vector3::new(3.35,0.,STAIR_Z)}else{Vector3::new(9.5,FLOOR,-5.25)}}
    #[func]
    fn portal_pair(&self,a:Vector3,b:Vector3)->bool{(near(a,UPPER,0.035)&&near(b,LOWER,0.035))||(near(a,LOWER,0.035)&&near(b,UPPER,0.035))}
    #[func]
    fn landing_alignment(&self,a:Vector3,b:Vector3)->bool{(near(a,APPROACH,0.035)&&near(b,LOWER,0.035))||(near(a,LOWER,0.035)&&near(b,APPROACH,0.035))}
    #[func]
    fn cross_floor_route(&mut self,from:Vector3,to:Vector3,size:f64)->Array<Vector3>{
        let empty=Array::new();
        let Some(mut basement)=self.basement() else{return empty;};
        let source_lower=from.y< -1.6;let target_lower=to.y< -1.6;
        if source_lower==target_lower{return empty;}
        let entry=self.portal(source_lower);let exit=self.portal(target_lower);
        let first_goal=if source_lower{APPROACH}else{entry};
        let mut first=if source_lower{basement.call("route",&[from.to_variant(),first_goal.to_variant(),size.to_variant()]).to::<Array<Vector3>>()}else{self.route(from,first_goal,size)};
        if first.is_empty(){if from.distance_to(first_goal)>0.12{return empty;}first.push(first_goal);}
        if first.back().unwrap().distance_to(first_goal)>0.08{return empty;}
        if source_lower{
            if !boolv(basement.call("segment_clear",&[APPROACH.to_variant(),entry.to_variant(),size.to_variant()])){return empty;}
            first.push(entry);
        }
        let second_start=if target_lower{APPROACH}else{exit};
        let second=if target_lower{basement.call("route",&[second_start.to_variant(),to.to_variant(),size.to_variant()]).to::<Array<Vector3>>()}else{self.route(second_start,to,size)};
        if second.is_empty()&&second_start.distance_to(to)>0.12{return empty;}
        if !second.is_empty()&&second.back().unwrap().distance_to(to)>0.12{return empty;}
        let mut result=first.duplicate_shallow();result.push(exit);
        if target_lower{
            if !boolv(basement.call("segment_clear",&[exit.to_variant(),APPROACH.to_variant(),size.to_variant()])){return empty;}
            result.push(APPROACH);
        }
        for point in second.iter_shared(){if result.back().unwrap().distance_to(point)>0.02{result.push(point);}}
        result
    }
    #[func]
    fn route(&mut self,from:Vector3,to:Vector3,size:f64)->Array<Vector3>{
        if (from.y< -1.6)!=(to.y< -1.6){return self.cross_floor_route(from,to,size);}
        let Some(h)=self.stage() else{return Array::new();};
        for v in arr(&h,"rat_passages").iter_shared(){
            let d=v.to::<VarDictionary>();let a=p(&d,"a");let b=p(&d,"b");
            let opposite=if near(to,a,0.02){b}else if near(to,b,0.02){a}else{continue;};
            let axis=(to-opposite).normalized_or_zero();let center=p(&d,"center");
            if (from-center).dot(axis)>=0. || f(&d,"width")<size*0.60+0.02 || f(&d,"height")<size*0.455+0.015{continue;}
            let align=center-axis*0.62;
            if !self.segment_clear(align,to,size,true){continue;}
            let mut aligned=self._ordinary_route(from,align,size);
            if aligned.is_empty()||aligned.back().unwrap().distance_to(align)>0.02{continue;}
            aligned.push(to);return aligned;
        }
        self._ordinary_route(from,to,size)
    }
    #[func]
    fn passage_alignment(&self,near_point:Vector3,far:Vector3)->bool{
        let Some(h)=self.stage() else{return false;};
        for v in arr(&h,"rat_passages").iter_shared(){
            let d=v.to::<VarDictionary>();let a=p(&d,"a");let b=p(&d,"b");let c=p(&d,"center");
            let align_a=c+(a-c).normalized_or_zero()*0.62;
            let align_b=c+(b-c).normalized_or_zero()*0.62;
            if (near(near_point,align_a,0.02)&&near(far,b,0.02))||(near(near_point,align_b,0.02)&&near(far,a,0.02)){return true;}
        }
        false
    }
    #[func]
    fn _ordinary_route(&mut self,mut from:Vector3,mut to:Vector3,size:f64)->Array<Vector3>{
        let mut result=Array::new();from.y=0.;to.y=0.;
        if self.segment_clear(from,to,size,true){result.push(to);return result;}
        let grid=self.grid_for(size);
        let path={
            let inner=grid.bind();
            let Some(first)=self.nearest(&inner,from,size) else{return result;};
            let Some(last)=self.nearest(&inner,to,size) else{return result;};
            inner.get_id_path(first,last)
        };
        if path.is_empty(){return result;}
        for i in path.iter_shared(){let pt=point(i);if pt.distance_to(from)>0.12{result.push(pt);}}
        if !result.is_empty()&&self.segment_clear(result.back().unwrap(),to,size,true){result.push(to);}
        else if result.is_empty()&&self.segment_clear(from,to,size,true){result.push(to);}
        result
    }
    #[func]
    fn choose_refuge(&mut self,from:Vector3,threat:Vector3,size:f64)->VarDictionary{
        let Some(mut h)=self.stage() else{return VarDictionary::new();};
        let mut candidates:Vec<(f64,VarDictionary)>=Vec::new();
        for v in arr(&h,"rat_hideouts").iter_shared(){
            let item=v.to::<VarDictionary>();if f(&item,"height")<0.455*size+0.015{continue;}
            let spot=p(&item,"point");let dist=from.distance_to(spot) as f64;
            if dist>9. || !boolv(h.call("rat_clear_at",&[spot.to_variant(),size.to_variant(),true.to_variant()])){continue;}
            if threat.distance_to(spot)<from.distance_to(threat)*0.60{continue;}
            candidates.push((dist-threat.distance_to(spot) as f64*0.18,item));
        }
        for v in arr(&h,"rat_passages").iter_shared(){
            let item=v.to::<VarDictionary>();if f(&item,"width")<size*0.60+0.02||f(&item,"height")<size*0.455+0.015{continue;}
            let a=p(&item,"a");let b=p(&item,"b");
            let (near_point,far)=if from.distance_to(a)<from.distance_to(b){(a,b)}else{(b,a)};
            if from.distance_to(near_point)>5. || threat.distance_to(far)<threat.distance_to(near_point){continue;}
            let mut candidate=VarDictionary::new();candidate.set("id",&item.get_or_nil("id"));candidate.set("point",far);candidate.set("height",&item.get_or_nil("height"));candidate.set("passage",true);
            candidates.push((from.distance_to(near_point) as f64+1.25,candidate));
        }
        candidates.sort_by(|a,b|a.0.total_cmp(&b.0));
        for (_,item) in candidates.into_iter().take(3){
            let points=self.route(from,p(&item,"point"),size);if points.is_empty(){continue;}
            let mut d=VarDictionary::new();d.set("id",&item.get_or_nil("id"));d.set("point",p(&item,"point"));d.set("passage",&item.get("passage").unwrap_or_else(||false.to_variant()));d.set("path",&points);return d;
        }
        VarDictionary::new()
    }
}
