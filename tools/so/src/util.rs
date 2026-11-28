use serde_json::Value;
use sha2::{Digest, Sha256};
use std::path::{Path, PathBuf};

pub struct Fail {
    pub code: u8,
    pub msg: String,
}

pub type Res<T> = Result<T, Fail>;

pub fn fail(code: u8, msg: impl Into<String>) -> Fail {
    Fail {
        code,
        msg: msg.into(),
    }
}

/// Repo root: $SO_ROOT, else the nearest ancestor of the cwd holding data/courts.json.
pub fn repo_root() -> Res<PathBuf> {
    if let Ok(r) = std::env::var("SO_ROOT") {
        return Ok(PathBuf::from(r));
    }
    let cwd = std::env::current_dir().map_err(|e| fail(1, e.to_string()))?;
    cwd.ancestors()
        .find(|d| d.join("data/courts.json").is_file())
        .map(Path::to_path_buf)
        .ok_or_else(|| fail(1, "so: not inside a standing-orders checkout (no data/courts.json)"))
}

pub fn read_json(p: &Path) -> Res<Value> {
    let s = std::fs::read_to_string(p).map_err(|e| fail(1, format!("{}: {e}", p.display())))?;
    serde_json::from_str(&s).map_err(|e| fail(1, format!("{}: {e}", p.display())))
}

/// Write pretty JSON with a trailing newline; skip the write when the bytes are unchanged.
pub fn write_json(p: &Path, v: &Value) -> Res<bool> {
    let s = serde_json::to_string_pretty(v).map_err(|e| fail(1, e.to_string()))? + "\n";
    if std::fs::read_to_string(p).ok().as_deref() == Some(s.as_str()) {
        return Ok(false);
    }
    if let Some(d) = p.parent() {
        std::fs::create_dir_all(d).map_err(|e| fail(1, format!("{}: {e}", d.display())))?;
    }
    std::fs::write(p, s).map_err(|e| fail(1, format!("{}: {e}", p.display())))?;
    Ok(true)
}

pub fn sha256_file(p: &Path) -> Res<String> {
    let b = std::fs::read(p).map_err(|e| fail(1, format!("{}: {e}", p.display())))?;
    Ok(format!("{:x}", Sha256::digest(&b)))
}
