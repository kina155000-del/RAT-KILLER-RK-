//! Native visual-only district scene. Immutable authored mesh transforms,
//! labels, exact lot footprints and lighting are data, not executable scripts.
use godot::prelude::*;
use godot::classes::{Node3D,Engine,SceneTree,Window,Mesh,ArrayMesh,BoxMesh,SphereMesh,CylinderMesh,SurfaceTool,StandardMaterial3D,Image,ImageTexture,RandomNumberGenerator,MultiMesh,MultiMeshInstance3D,Label3D,SpotLight3D};
use godot::classes::{file_access::CompressionMode,base_material_3d::{Flags,Feature,TextureParam,CullMode},image::Format,mesh::PrimitiveType,multi_mesh::TransformFormat,geometry_instance_3d::ShadowCastingSetting,light_3d::Param};
use serde_json::Value;
use std::sync::OnceLock;
fn n(a:&Value)->f32{a.as_f64().unwrap() as f32}
fn v(a:&Value)->Vector3{Vector3::new(n(&a[0]),n(&a[1]),n(&a[2]))}
fn col(a:&Value)->Color{Color::from_rgba(n(&a[0]),n(&a[1]),n(&a[2]),n(&a[3]))}
fn rect(a:&Value)->Rect2{Rect2::from_components(n(&a[0]),n(&a[1]),n(&a[2]),n(&a[3]))}
fn txt(a:&Value)->&str{a.as_str().unwrap()}
fn i(a:&Value)->i64{a.as_i64().or_else(||a.as_f64().map(|x|x as i64)).unwrap()}
fn list(a:&Value)->&Vec<Value>{a.as_array().unwrap()}
fn authored()->&'static Value{static DATA:OnceLock<Value>=OnceLock::new();DATA.get_or_init(||{let bytes=PackedByteArray::from(&include_bytes!("neighborhood_authored.json.zlib")[..]);let size=include_str!("neighborhood_authored_size.txt").parse::<usize>().unwrap();let decompressed=bytes.decompress(size,CompressionMode::DEFLATE).expect("authored district asset");serde_json::from_slice(decompressed.as_slice()).expect("authored district JSON")})}
fn root()->Option<Gd<Window>>{Engine::singleton().get_main_loop().and_then(|m|m.try_cast::<SceneTree>().ok()).and_then(|t|t.get_root())}
fn mats()->VarDictionary{if let Some(mut r)=root(){if r.has_meta("rk_district_mats"){return r.get_meta("rk_district_mats").to::<VarDictionary>();}let d=VarDictionary::new();r.set_meta("rk_district_mats",&d.to_variant());d}else{VarDictionary::new()}}
fn grain()->Gd<ImageTexture>{if let Some(mut r)=root(){if r.has_meta("rk_district_grain"){return r.get_meta("rk_district_grain").to::<Gd<ImageTexture>>();}let t=make_grain();r.set_meta("rk_district_grain",&t.to_variant());t}else{make_grain()}}
fn make_grain()->Gd<ImageTexture>{let mut im=Image::create(96,96,false,Format::RGB8).unwrap();let mut rng=RandomNumberGenerator::new_gd();rng.set_seed(73217);for y in 0..96{for x in 0..96{let mut v=rng.randf_range(0.76,0.98);if rng.randf()<0.045{v-=0.12;}im.set_pixel(x,y,Color::from_rgb(v,v,v));}}im.generate_mipmaps();ImageTexture::create_from_image(&im).unwrap()}
#[derive(GodotClass)]
#[class(base=Node3D,init)]
pub(crate) struct RKNeighborhood{
 #[var] quality:i64,#[var] batches:VarDictionary,#[var] meshes:VarDictionary,#[var] #[init(val="Calles".into())] zone:GString,
 #[var] roads:Array<Rect2>,#[var] lots:Array<Rect2>,#[var] structures:Array<Rect2>,#[var] upright:Array<Rect2>,
 #[var] painted_lines:i64,#[var] crosswalks:i64,#[var] house_count:i64,#[var] pole_count:i64,#[var] parked_count:i64,#[var] urban_props:i64,#[var] total_instances:i64,#[var] total_batches:i64,
}
#[godot_api]
impl RKNeighborhood{
 #[func] fn yard()->Rect2{Rect2::from_components(-14.,-13.4,28.,26.6)}
 #[func] fn extraction_lane()->Rect2{Rect2::from_components(-26.,16.9,55.,3.3)}
 #[func] fn road_z()->f64{21.}
 #[func] fn road_width()->f64{10.}
 #[func] fn side_x()->f64{39.}
 #[func] fn side_width()->f64{8.8}
 #[func] fn rear_z()->f64{-29.}
 #[func] fn rear_width()->f64{7.2}
 #[func] fn materials()->VarDictionary{mats()}
 #[func] fn mesh_for(&mut self,kind:GString)->Gd<Mesh>{if let Some(x)=self.meshes.get(&kind){return x.to::<Gd<Mesh>>();}let mesh:Gd<Mesh>=match kind.to_string().as_str(){"sphere"=>{let mut m=SphereMesh::new_gd();m.set_radius(0.5);m.set_height(1.);m.set_radial_segments(if self.quality>0{12}else{8});m.set_rings(if self.quality>0{6}else{4});m.upcast()},"cylinder"|"cone"|"octagon"=>{let mut m=CylinderMesh::new_gd();m.set_height(1.);m.set_bottom_radius(0.5);m.set_top_radius(if kind=="cone"{0.}else{0.5});m.set_radial_segments(if kind=="octagon"{8}else if self.quality>0{12}else{8});m.upcast()},"gable"=>Self::gable_mesh().upcast(),_=>BoxMesh::new_gd().upcast()};self.meshes.set(&kind,&mesh);mesh}
 #[func] fn gable_mesh()->Gd<ArrayMesh>{let v=|x,y,z|Vector3::new(x,y,z);let vertices=[v(-0.5,-0.5,-0.5),v(0.5,-0.5,-0.5),v(0.,0.5,-0.5),v(-0.5,-0.5,0.5),v(0.5,-0.5,0.5),v(0.,0.5,0.5)];let tri=[0,1,2,3,5,4,0,3,4,0,4,1,0,2,5,0,5,3,1,4,5,1,5,2];let mut st=SurfaceTool::new_gd();st.begin(PrimitiveType::TRIANGLES);for i in tri{st.add_vertex(vertices[i]);}st.generate_normals();st.commit().unwrap()}
 #[func] fn surface_for(id:GString)->Gd<StandardMaterial3D>{let mut cache=mats();if let Some(x)=cache.get(&id){return x.to::<Gd<StandardMaterial3D>>();}let mut m=StandardMaterial3D::new_gd();m.set_albedo(Color::WHITE);m.set("vertex_color_use_as_albedo",&true.to_variant());m.set_flag(Flags::SRGB_VERTEX_COLOR,true);m.set_roughness(0.82);
 if ["asphalt","stone","lawn"].contains(&id.to_string().as_str()){m.set_texture(TextureParam::ALBEDO,&grain());m.set_flag(Flags::UV1_USE_TRIPLANAR,true);m.set_flag(Flags::UV1_USE_WORLD_TRIPLANAR,true);m.set_uv1_scale(Vector3::ONE*if id=="asphalt"{1.7}else{0.75});}
 if id=="glass"{m.set_roughness(0.28);}let emissive=match id.to_string().as_str(){"warm"=>Some((Color::from_rgb(1.,0.76,0.43),0.40)),"lamp"=>Some((Color::from_rgb(1.,0.83,0.55),1.25)),"red_lamp"=>Some((Color::from_rgb(0.73,0.11,0.07),0.25)),_=>None};if let Some((c,e))=emissive{m.set_feature(Feature::EMISSION,true);m.set_emission(c);m.set_emission_energy_multiplier(e);}if id=="roof"{m.set_cull_mode(CullMode::DISABLED);}cache.set(&id,&m);m}
 #[func(gd_self)] fn build(mut this:Gd<Self>,level:i64){this.set_name("RKNeighborhood");let level=level.clamp(0,2);let row=&authored()[if level==0{0}else{1}];{
 let mut a=this.bind_mut();a.quality=level;a.zone=txt(&row["zone"]).into();a.roads=list(&row["roads"]).iter().map(rect).collect();a.lots=list(&row["lots"]).iter().map(rect).collect();a.structures=list(&row["structures"]).iter().map(rect).collect();a.upright=list(&row["upright"]).iter().map(rect).collect();a.painted_lines=i(&row["painted_lines"]);a.crosswalks=i(&row["crosswalks"]);a.house_count=i(&row["house_count"]);a.pole_count=i(&row["pole_count"]);a.parked_count=i(&row["parked_count"]);a.urban_props=i(&row["urban_props"]);a.total_instances=i(&row["total_instances"]);a.total_batches=list(&row["batches"]).len() as i64;}
 for l in list(&row["lights"]){let mut light=SpotLight3D::new_alloc();light.set_name(txt(&l[0]));light.set_position(v(&l[1]));light.set_rotation_degrees(v(&l[2]));light.set_color(col(&l[3]));light.set_param(Param::ENERGY,n(&l[4]));light.set_param(Param::RANGE,n(&l[5]));light.set_param(Param::SPOT_ANGLE,n(&l[6]));light.set_param(Param::SPOT_ATTENUATION,n(&l[7]));light.set_shadow(l[8].as_bool().unwrap());light.set_cull_mask(i(&l[9]) as u32);this.add_child(&light);}
 for l in list(&row["labels"]){let mut label=Label3D::new_alloc();label.set_text(txt(&l[0]));label.set_position(v(&l[1]));label.set_rotation(v(&l[2]));label.set_font_size(i(&l[3]) as i32);label.set_pixel_size(n(&l[4]));label.set_modulate(col(&l[5]));label.set_outline_size(i(&l[6]) as i32);label.set("no_depth_test",&l[7].as_bool().unwrap().to_variant());this.add_child(&label);}
 let mut container=Node3D::new_alloc();container.set_name("UrbanBatches");this.add_child(&container);
 for batch in list(&row["batches"]){let mut mesh=MultiMesh::new_gd();mesh.set_transform_format(TransformFormat::TRANSFORM_3D);mesh.set_use_colors(true);let model=this.bind_mut().mesh_for(txt(&batch[1]).into());mesh.set_mesh(&model);let pieces=list(&batch[3]);mesh.set_instance_count(pieces.len() as i32);for(idx,p)in pieces.iter().enumerate(){let basis=Basis::from_cols(v(&p[0]),v(&p[1]),v(&p[2]));mesh.set_instance_transform(idx as i32,Transform3D::new(basis,v(&p[3])));mesh.set_instance_color(idx as i32,col(&p[4]));}let mut node=MultiMeshInstance3D::new_alloc();node.set_name(&format!("{}_{}",txt(&batch[0]),container.get_child_count()));node.set_multimesh(&mesh);node.set_material_override(&Self::surface_for(txt(&batch[2]).into()));node.set_cast_shadows_setting(ShadowCastingSetting::OFF);container.add_child(&node);}
 }
}
