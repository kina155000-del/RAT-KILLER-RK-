//! Atomic same-directory profile commits. All paths are provided by the
//! game's isolated profile directory; this module has no network access.
use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::{Path, PathBuf};
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Status {
    Missing,
    Invalid,
    Future,
    Valid,
}
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Recovery {
    Primary,
    Temporary,
    Backup,
    Fresh,
    Future,
    Damaged,
}
pub fn choose(primary: Status, temporary: Status, backup: Status) -> Recovery {
    if [primary, temporary, backup].contains(&Status::Future) {
        Recovery::Future
    } else if primary == Status::Valid {
        Recovery::Primary
    } else if temporary == Status::Valid {
        Recovery::Temporary
    } else if backup == Status::Valid {
        Recovery::Backup
    } else if [primary, temporary, backup]
        .iter()
        .all(|s| *s == Status::Missing)
    {
        Recovery::Fresh
    } else {
        Recovery::Damaged
    }
}
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SaveError {
    Future,
    Recover,
    Write,
    Verify,
    Backup,
    Damage,
    Confirm,
}
impl SaveError {
    pub fn message(self) -> &'static str {
        match self {
            Self::Future => "Perfil de una versión más reciente. No se sobrescribirá.",
            Self::Recover => "No se pudo conservar la copia recuperada.",
            Self::Write => "No se pudo escribir el perfil temporal.",
            Self::Verify => "No se pudo verificar el perfil temporal.",
            Self::Backup => "No se pudo conservar la copia del perfil.",
            Self::Damage => "No se pudo conservar el archivo de perfil dañado.",
            Self::Confirm => "No se pudo confirmar el guardado. Inténtalo de nuevo.",
        }
    }
}
fn suffix(base: &Path, extra: &str) -> PathBuf {
    let mut name = base.as_os_str().to_owned();
    name.push(extra);
    PathBuf::from(name)
}
fn remove_file(path: &Path) -> std::io::Result<()> {
    if path.is_file() {
        fs::remove_file(path)
    } else {
        Ok(())
    }
}
pub fn commit<F, V>(
    base: &Path,
    bytes: &[u8],
    mut inspect: F,
    mut verify: V,
) -> Result<f64, SaveError>
where
    F: FnMut(&Path) -> Status,
    V: FnMut(&Path) -> Option<f64>,
{
    let tmp = suffix(base, ".tmp");
    let bak = suffix(base, ".bak");
    let primary = inspect(base);
    let backup = inspect(&bak);
    let pending = inspect(&tmp);
    if [primary, backup, pending].contains(&Status::Future) {
        return Err(SaveError::Future);
    }
    if primary != Status::Valid && pending == Status::Valid {
        if remove_file(&bak).is_err() || fs::rename(&tmp, &bak).is_err() {
            return Err(SaveError::Recover);
        }
    }
    let mut temporary = OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(true)
        .open(&tmp)
        .map_err(|_| SaveError::Write)?;
    let written = temporary
        .write_all(bytes)
        .and_then(|_| temporary.flush())
        .and_then(|_| temporary.sync_all());
    drop(temporary);
    if written.is_err() || fs::read(&tmp).ok().as_deref() != Some(bytes) {
        let _ = remove_file(&tmp);
        return Err(SaveError::Verify);
    }
    let Some(sensitivity) = verify(&tmp) else {
        let _ = remove_file(&tmp);
        return Err(SaveError::Verify);
    };
    if primary == Status::Valid {
        if remove_file(&bak).is_err() || fs::rename(base, &bak).is_err() {
            let _ = remove_file(&tmp);
            return Err(SaveError::Backup);
        }
    } else if primary == Status::Invalid {
        let mut damaged = suffix(base, ".damaged");
        let mut index = 0;
        while damaged.exists() {
            index += 1;
            damaged = suffix(base, &format!(".damaged.{index}"));
        }
        if fs::rename(base, &damaged).is_err() {
            let _ = remove_file(&tmp);
            return Err(SaveError::Damage);
        }
    }
    if fs::rename(&tmp, base).is_err() {
        let _ = remove_file(&tmp);
        if !base.is_file() && inspect(&bak) == Status::Valid {
            let _ = fs::rename(&bak, base);
        }
        return Err(SaveError::Confirm);
    }
    Ok(sensitivity)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{SystemTime, UNIX_EPOCH};
    fn inspect(p: &Path) -> Status {
        match fs::read(p) {
            Ok(v) if v == b"future" => Status::Future,
            Ok(v) if v.is_empty() => Status::Invalid,
            Ok(_) => Status::Valid,
            Err(_) => Status::Missing,
        }
    }
    #[test]
    fn recovery_priority_and_future_protection() {
        use Recovery::*;
        use Status::{Invalid, Missing, Valid};
        assert_eq!(choose(Valid, Status::Future, Valid), Future);
        assert_eq!(choose(Valid, Valid, Valid), Primary);
        assert_eq!(choose(Invalid, Valid, Valid), Temporary);
        assert_eq!(choose(Missing, Invalid, Valid), Backup);
        assert_eq!(choose(Missing, Missing, Missing), Fresh);
        assert_eq!(choose(Missing, Invalid, Missing), Damaged);
    }
    #[test]
    fn commit_rotates_and_never_overwrites_future_or_bad_transaction() {
        let dir = std::env::temp_dir().join(format!(
            "rk_rust_storage_{}_{}",
            std::process::id(),
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir_all(&dir).unwrap();
        let profile = dir.join("profile.json");
        assert_eq!(commit(&profile, b"first", inspect, |_| Some(0.9)), Ok(0.9));
        assert_eq!(commit(&profile, b"second", inspect, |_| Some(1.0)), Ok(1.0));
        assert_eq!(fs::read(&profile).unwrap(), b"second");
        assert_eq!(fs::read(suffix(&profile, ".bak")).unwrap(), b"first");
        assert_eq!(
            commit(&profile, b"rejected", inspect, |_| None),
            Err(SaveError::Verify)
        );
        assert_eq!(fs::read(&profile).unwrap(), b"second");
        fs::write(suffix(&profile, ".tmp"), b"future").unwrap();
        assert_eq!(
            commit(&profile, b"third", inspect, |_| Some(1.0)),
            Err(SaveError::Future)
        );
        assert_eq!(fs::read(suffix(&profile, ".tmp")).unwrap(), b"future");
        fs::remove_dir_all(dir).unwrap();
    }
}
