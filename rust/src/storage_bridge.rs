use crate::storage::{self, Status};
use godot::classes::Object;
use godot::prelude::*;
use std::path::Path;

fn candidate(profile: &mut Gd<Object>, path: &Path) -> VarDictionary {
    let p = path.to_string_lossy().into_owned();
    profile
        .call("_read_candidate", &[p.to_variant()])
        .try_to::<VarDictionary>()
        .unwrap_or_default()
}
fn status(data: &VarDictionary) -> Status {
    match data
        .get_or_nil("status")
        .try_to::<GString>()
        .unwrap_or_default()
        .to_string()
        .as_str()
    {
        "valid" => Status::Valid,
        "missing" => Status::Missing,
        "future" => Status::Future,
        _ => Status::Invalid,
    }
}
fn verify_candidate(
    profile: &mut Gd<Object>,
    path: &Path,
    encoded: &[u8],
    data: &VarDictionary,
) -> Option<f64> {
    if std::fs::read(path).ok().as_deref() != Some(encoded) {
        return None;
    }
    let checked = candidate(profile, path);
    if status(&checked) != Status::Valid {
        return None;
    }
    let mut saved = checked.get_or_nil("data").try_to::<VarDictionary>().ok()?;
    let restored = saved.get_or_nil("sensitivity").try_to::<f64>().ok()?;
    let expected = data.get_or_nil("sensitivity").try_to::<f64>().ok()?;
    if !expected.is_finite() || !restored.is_finite() || (restored - expected).abs() > 1e-12 {
        return None;
    }
    saved.set("sensitivity", expected);
    if &saved != data {
        return None;
    }
    Some(restored)
}
pub fn verify(
    mut profile: Gd<Object>,
    path: GString,
    encoded: GString,
    data: VarDictionary,
    error: i64,
) -> VarDictionary {
    let mut result = VarDictionary::new();
    if error != 0 {
        return result;
    }
    let path = path.to_string();
    let encoded = encoded.to_string();
    if let Some(s) = verify_candidate(&mut profile, Path::new(&path), encoded.as_bytes(), &data) {
        result.set("sensitivity", s);
    }
    result
}
pub fn commit(
    profile: Gd<Object>,
    path: GString,
    encoded: GString,
    data: VarDictionary,
) -> VarDictionary {
    let path = path.to_string();
    let encoded = encoded.to_string();
    let mut inspect_profile = profile.clone();
    let mut verify_profile = profile;
    let result = storage::commit(
        Path::new(&path),
        encoded.as_bytes(),
        |p| status(&candidate(&mut inspect_profile, p)),
        |p| verify_candidate(&mut verify_profile, p, encoded.as_bytes(), &data),
    );
    let mut out = VarDictionary::new();
    match result {
        Ok(s) => {
            out.set("ok", true);
            out.set("sensitivity", s);
        }
        Err(e) => {
            out.set("ok", false);
            out.set("future", e == storage::SaveError::Future);
            out.set("message", e.message());
        }
    }
    out
}
