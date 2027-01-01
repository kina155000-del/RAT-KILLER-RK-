use crate::{
    controls_bridge, profile_json, save_normalize,
    storage::{self, Recovery, Status},
};
use godot::prelude::*;
use std::path::Path;

pub struct Context {
    defaults: VarDictionary,
    rows: VarArray,
    button_max: i64,
    axis_max: i64,
}
impl Context {
    pub fn new(defaults: VarDictionary, rows: VarArray, button_max: i64, axis_max: i64) -> Self {
        Self {
            defaults,
            rows,
            button_max,
            axis_max,
        }
    }
    pub fn read(&self, path: &Path) -> VarDictionary {
        let bytes = match std::fs::read(path) {
            Ok(bytes) => bytes,
            Err(err) if err.kind() == std::io::ErrorKind::NotFound => {
                return status_dict("missing");
            }
            Err(_) => return status_dict("invalid"),
        };
        let Some(raw) = profile_json::parse(&bytes) else {
            return status_dict("invalid");
        };
        let controls = controls_bridge::sanitize(
            raw.get_or_nil("controls"),
            self.rows.clone(),
            self.button_max,
            self.axis_max,
        );
        save_normalize::normalize(&raw, &self.defaults, controls)
    }
    pub fn load(&self, path: &str) -> VarDictionary {
        let primary = self.read(Path::new(path));
        let temporary = self.read(Path::new(&format!("{path}.tmp")));
        let backup = self.read(Path::new(&format!("{path}.bak")));
        let choice = storage::choose(status(&primary), status(&temporary), status(&backup));
        let mut result = VarDictionary::new();
        let (selected, warning) = match choice {
            Recovery::Primary => (primary.get_or_nil("data"), ""),
            Recovery::Temporary => (
                temporary.get_or_nil("data"),
                "Perfil recuperado de una copia local.",
            ),
            Recovery::Backup => (
                backup.get_or_nil("data"),
                "Perfil recuperado de una copia local.",
            ),
            Recovery::Fresh => (self.defaults.to_variant(), ""),
            Recovery::Future => (
                Variant::nil(),
                "Perfil de una versión más reciente. No se sobrescribirá.",
            ),
            Recovery::Damaged => (
                Variant::nil(),
                "Perfil dañado. Archivos conservados; guardado desactivado.",
            ),
        };
        result.set(
            "ok",
            !matches!(choice, Recovery::Future | Recovery::Damaged),
        );
        result.set("warning", warning);
        result.set("data", &selected);
        result
    }
}
fn status_dict(value: &str) -> VarDictionary {
    let mut result = VarDictionary::new();
    result.set("status", value);
    result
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
    ctx: &Context,
    path: &Path,
    encoded: &[u8],
    data: &VarDictionary,
) -> Option<f64> {
    if std::fs::read(path).ok().as_deref() != Some(encoded) {
        return None;
    }
    let checked = ctx.read(path);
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
    ctx: Context,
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
    if let Some(s) = verify_candidate(&ctx, Path::new(&path), encoded.as_bytes(), &data) {
        result.set("sensitivity", s);
    }
    result
}
pub fn commit(ctx: Context, path: GString, data: VarDictionary) -> VarDictionary {
    let path = path.to_string();
    let result = match profile_json::encode(&data) {
        Some(encoded) => storage::commit(
            Path::new(&path),
            encoded.as_bytes(),
            |p| status(&ctx.read(p)),
            |p| verify_candidate(&ctx, p, encoded.as_bytes(), &data),
        ),
        None => Err(storage::SaveError::Verify),
    };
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
