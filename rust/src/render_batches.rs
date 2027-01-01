//! Render-only native MultiMesh batches. Real colliders and independent
//! interactive art remain untouched; disabling optimization restores source meshes.
use crate::rat_body::RKRat;
use godot::classes::base_material_3d::{Feature,Transparency};
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::classes::multi_mesh::TransformFormat;
use godot::classes::{DisplayServer,INode3D,MeshInstance3D,MultiMesh,MultiMeshInstance3D,Node3D,PrimitiveMesh,StandardMaterial3D};
use godot::prelude::*;
use std::collections::{HashMap,HashSet};
fn performance(node:&Gd<Node3D>)->bool{
    node.get_tree().get_root().and_then(|r|r.get_node_or_null("Profile")).is_none_or(|p|p.get("performance_mode").try_to::<bool>().unwrap_or(true))
}
fn cell(p:Vector3,step:f64)->Vector2i{Vector2i::new((p.x as f64/step).floor() as i32,(p.z as f64/step).floor() as i32)}
#[derive(GodotClass)]
#[class(base=Node3D,init)]
pub struct RKStaticBatches{
    base:Base<Node3D>,
    #[var] groups:Array<VarDictionary>,
    #[var] source_count:i64,
    #[var] batch_count:i64,
    #[var(no_set)] active:bool,
}
#[godot_api]
impl INode3D for RKStaticBatches{
    #[func(gd_self)]
    fn process(this:Gd<Self>,_delta:f64){let active=performance(&this.clone().upcast());Self::set_active(this,active);}
}
#[godot_api]
impl RKStaticBatches{
    #[func(gd_self)]
    fn build(mut this:Gd<Self>,mut parent:Gd<Node3D>,excluded:VarArray){
        this.set_name("ArchitectureBatches");parent.add_child(&this);
        // Stable first-seen order keeps renderer and inspection semantics.
        let mut ids:HashMap<(i32,i32,u32,i32,i64,i64),usize>=HashMap::new();
        let mut pending:Vec<Vec<Gd<MeshInstance3D>>>=Vec::new();
        for child in parent.get_children().iter_shared(){
            if excluded.contains(&child.to_variant()){continue;}
            let Ok(part)=child.try_cast::<MeshInstance3D>() else{continue;};
            let Some(mesh)=part.get_mesh() else{continue;};
            if !part.is_visible()||!mesh.clone().try_cast::<PrimitiveMesh>().is_ok()||mesh.get_surface_count()!=1{continue;}
            let Some(mat)=part.get_active_material(0).and_then(|m|m.try_cast::<StandardMaterial3D>().ok()) else{continue;};
            if mat.get_transparency()!=Transparency::DISABLED||mat.get_feature(Feature::EMISSION){continue;}
            let bounds=part.get_transform()*mesh.get_aabb();
            if bounds.size.x.max(bounds.size.z)>6.||bounds.size.y>4.{continue;}
            let xy=cell(bounds.center(),6.);
            let key=(xy.x,xy.y,part.get_layer_mask(),part.get_cast_shadows_setting().ord(),mesh.instance_id().to_i64(),mat.instance_id().to_i64());
            let index=*ids.entry(key).or_insert_with(||{pending.push(Vec::new());pending.len()-1});
            pending[index].push(part);
        }
        let mut groups=Array::<VarDictionary>::new();
        let mut sources_total=0_i64;
        for parts in pending{
            if parts.len()<3{continue;}
            let first=&parts[0];let mesh=first.get_mesh().unwrap();
            let mut mm=MultiMesh::new_gd();mm.set_transform_format(TransformFormat::TRANSFORM_3D);mm.set_mesh(&mesh);mm.set_instance_count(parts.len() as i32);
            let mut bounds=Aabb::new(Vector3::ZERO,Vector3::ZERO);
            let mut sources=Array::<Gd<MeshInstance3D>>::new();
            for (i,part) in parts.iter().enumerate(){
                let tx=part.get_transform();mm.set_instance_transform(i as i32,tx);
                let b=tx*part.get_mesh().unwrap().get_aabb();bounds=if i==0{b}else{bounds.merge(b)};
                sources.push(part);
            }
            mm.set_custom_aabb(bounds);
            let mut batch=MultiMeshInstance3D::new_alloc();batch.set_multimesh(&mm);
            batch.set_material_override(first.get_active_material(0).as_ref());
            batch.set_cast_shadows_setting(first.get_cast_shadows_setting());batch.set_layer_mask(first.get_layer_mask());this.add_child(&batch);
            let mut group=VarDictionary::new();group.set("view",&batch);group.set("sources",&sources);groups.push(&group);
            sources_total+=parts.len() as i64;batch.hide();
        }
        {let mut s=this.bind_mut();s.source_count=sources_total;s.batch_count=groups.len() as i64;s.groups=groups;}
        let active=performance(&this.clone().upcast());Self::set_active(this,active);
    }
    #[func(gd_self)]
    fn set_active(mut this:Gd<Self>,value:bool){
        let groups={let mut s=this.bind_mut();if s.active==value{return;}s.active=value;s.groups.clone()};
        for group in groups.iter_shared(){
            let parts=group.get_or_nil("sources").to::<Array<Gd<MeshInstance3D>>>();
            for mut part in parts.iter_shared(){if part.is_instance_valid(){part.set_visible(!value);}}
            if let Ok(mut view)=group.get_or_nil("view").try_to::<Gd<MultiMeshInstance3D>>(){if view.is_instance_valid(){view.set_visible(value);}}
        }
    }
}
#[derive(GodotClass)]
#[class(base=Node3D,init)]
pub struct RKDistantRatBatches{
    base:Base<Node3D>,
    #[var] house:Option<Gd<Node3D>>,
    #[var] batches:VarDictionary,
    #[var] hidden:VarArray,
    #[var] source_count:i64,
    #[var] batch_surfaces:i64,
    #[var] individual_surfaces:i64,
}
#[godot_api]
impl INode3D for RKDistantRatBatches{
    #[func(gd_self)]
    fn process(this:Gd<Self>,_delta:f64){if DisplayServer::singleton().get_name().to_string()!="headless"{Self::refresh(this);}}
}
#[godot_api]
impl RKDistantRatBatches{
    #[func(gd_self)]
    fn setup(mut this:Gd<Self>,mut stage:Gd<Node3D>){
        this.bind_mut().house=Some(stage.clone());this.set_name("DistantRatBatches");stage.add_child(&this);
    }
    #[func(gd_self)]
    fn refresh(mut this:Gd<Self>){
        let (previous,mut batches,house)={let s=this.bind();(s.hidden.clone(),s.batches.clone(),s.house.clone())};
        let mut hidden=VarArray::new();let mut kept=HashSet::new();
        let mut source_count=0_i64;let mut batch_surfaces=0_i64;let mut individual_surfaces=0_i64;
        let mut indices:HashMap<(String,u32,i32,i32),usize>=HashMap::new();
        let mut pending:Vec<(VarArray,Vec<Gd<MeshInstance3D>>)>=Vec::new();
        if performance(&this.clone().upcast()){
            {let tree=this.get_tree();
                for node in tree.get_nodes_in_group("rats").iter_shared(){
                    let Ok(rat)=node.try_cast::<RKRat>() else{continue;};
                    let stage=rat.get("house").try_to::<Gd<Node3D>>().ok();
                    if stage!=house||rat.get("dead").try_to::<bool>().unwrap_or(true)||rat.get("visual_lod").try_to::<i64>().unwrap_or(0)!=2||!rat.is_visible_in_tree(){continue;}
                    let Ok(figure)=rat.get("visual_figure").try_to::<Gd<Node3D>>() else{continue;};
                    if !figure.is_instance_valid()||!figure.is_visible_in_tree(){continue;}
                    let Some(part)=figure.get_node_or_null("DistantMesh").and_then(|n|n.try_cast::<MeshInstance3D>().ok()) else{continue;};
                    if part.get_mesh().is_none(){continue;}
                    let xy=cell(part.get_global_position(),10.);let species=rat.get("species").to::<GString>();
                    let l=part.get_layer_mask();
                    let index=*indices.entry((species.to_string(),l,xy.x,xy.y)).or_insert_with(||{
                        let mut key=VarArray::new();key.push(&species);key.push(l as i64);key.push(xy);pending.push((key,Vec::new()));pending.len()-1
                    });
                    pending[index].1.push(part);
                }
            }
        }
        let mut used=Vec::<VarArray>::new();let inverse=this.get_global_transform().affine_inverse();
        for (key,parts) in pending{
            if parts.len()<3{continue;}
            let first=&parts[0];let mesh=first.get_mesh().unwrap();
            let mut batch=if let Some(v)=batches.get(&key){v.to::<Gd<MultiMeshInstance3D>>()}else{
                let mut batch=MultiMeshInstance3D::new_alloc();let mut mm=MultiMesh::new_gd();
                mm.set_transform_format(TransformFormat::TRANSFORM_3D);mm.set_mesh(&mesh);batch.set_multimesh(&mm);
                batch.set_cast_shadows_setting(ShadowCastingSetting::OFF);batch.set_layer_mask(first.get_layer_mask());this.add_child(&batch);batches.set(&key,&batch);batch
            };
            let mut multi=batch.get_multimesh().unwrap();
            if multi.get_instance_count()<parts.len() as i32{multi.set_instance_count((parts.len().max(4).next_power_of_two()) as i32);}
            multi.set_visible_instance_count(parts.len() as i32);
            let mut bounds=Aabb::new(Vector3::ZERO,Vector3::ZERO);
            for (i,mut part) in parts.iter().cloned().enumerate(){
                let tx=inverse*part.get_global_transform();multi.set_instance_transform(i as i32,tx);
                let b=tx*part.get_mesh().unwrap().get_aabb();bounds=if i==0{b}else{bounds.merge(b)};
                if part.is_visible(){part.hide();}
                kept.insert(part.instance_id().to_i64());hidden.push(&part);
            }
            multi.set_custom_aabb(bounds);if !batch.is_visible(){batch.show();}
            used.push(key);
            source_count+=parts.len() as i64;
            let surfaces=mesh.get_surface_count() as i64;batch_surfaces+=surfaces;individual_surfaces+=parts.len() as i64*surfaces;
        }
        for (key,v) in batches.iter_shared(){
            let k=key.to::<VarArray>();
            if !used.contains(&k){let mut batch=v.to::<Gd<MultiMeshInstance3D>>();if batch.is_visible(){batch.hide();}}
        }
        for value in previous.iter_shared(){
            if let Ok(mut part)=value.try_to::<Gd<MeshInstance3D>>(){if part.is_instance_valid()&&!kept.contains(&part.instance_id().to_i64()){part.show();}}
        }
        let mut s=this.bind_mut();s.hidden=hidden;s.batches=batches;s.source_count=source_count;s.batch_surfaces=batch_surfaces;s.individual_surfaces=individual_surfaces;
    }
}
