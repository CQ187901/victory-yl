//! Which textures something writes into, for finding what fills one the
//! picture needs and nothing writes (`VICTORY_LOG_TEX_WRITES`).
//!
//! Kinds are written as in `VICTORY_TEXTURE_BACK`: `<width>x<height>f<format>`,
//! comma separated. Unset: [`DEFAULT`], the kinds this build is looking at
//! (`128x128f35`, the terrain's table, and the two masks beside it). Each write
//! says the kind, the address the texture has this run, how many writes of
//! that kind came before, and which path wrote it, so that one run answers
//! whether a texture of that kind is ever written at all, and by which of the
//! copies, the uploads or the passes. Every `SAID` writes it also says that the
//! hook is called and which kinds pass through it, so that a run with nothing
//! said tells "never written" from "never asked".

use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Mutex;

use crate::object::This;

/// Watched unless `VICTORY_LOG_TEX_WRITES` says otherwise. Empty, so that a
/// stock run pays nothing: this hook sits on every texture write and every
/// unordered-access bind, and watching a kind there costs a description lookup
/// and two shared locks each time.
const DEFAULT: &str = "";

/// Writes between lines that say the hook is called at all.
const SAID: u64 = 4096;

/// Calls of [`write`], whatever kind they were of.
static CALLS: AtomicU64 = AtomicU64::new(0);
/// Writes said of each kind so far.
static COUNT: Mutex<Vec<((u64, u32, u32), usize)>> = Mutex::new(Vec::new());
/// Times each watched texture was bound for unordered access (by address).
static UAV: Mutex<Vec<(u64, usize)>> = Mutex::new(Vec::new());

/// Says that `texture` is bound for unordered access, so that a pass may write
/// it (a pass writes nothing the copies and uploads above would have shown).
pub(crate) fn uav(texture: This, pass: u64) {
    let kinds = wanted();
    if kinds.is_empty() {
        return;
    }
    let Some((w, h, f)) = crate::resource::texture_kind(texture) else {
        return;
    };
    if !kinds.contains(&(w, h, f)) {
        return;
    }
    let at = texture as u64;
    let n = {
        let mut bound = UAV.lock().unwrap_or_else(|e| e.into_inner());
        match bound.iter_mut().find(|(a, _)| *a == at) {
            Some((_, n)) => {
                *n += 1;
                *n
            }
            None => {
                bound.push((at, 1));
                1
            }
        }
    };
    if n <= 8 || n.is_multiple_of(256) {
        tracing::info!(
            kind = %format!("{w}x{h}f{f}"),
            at = %format!("{at:#x}"),
            pass = %format!("{pass:#x}"),
            binds = n,
            "a texture of a kind watched is bound for unordered access (VICTORY_LOG_TEX_WRITES)"
        );
    }
}

/// The kinds to say writes of.
fn wanted() -> &'static [(u64, u32, u32)] {
    static KINDS: std::sync::OnceLock<Vec<(u64, u32, u32)>> = std::sync::OnceLock::new();
    KINDS.get_or_init(|| {
        let from_env = std::env::var("VICTORY_LOG_TEX_WRITES").ok();
        let list = from_env.as_deref().unwrap_or(DEFAULT);
        let kinds: Vec<(u64, u32, u32)> = list
            .split(',')
            .filter_map(|k| {
                let (size, format) = k.trim().split_once('f')?;
                let (w, h) = size.split_once('x')?;
                Some((w.parse().ok()?, h.parse().ok()?, format.parse().ok()?))
            })
            .collect();
        tracing::info!(
            ?kinds,
            from_env = from_env.is_some(),
            "writes into these kinds of texture are said (VICTORY_LOG_TEX_WRITES)"
        );
        kinds
    })
}

/// Says that `texture` is written into by `how` (a path, named for the log).
pub(crate) fn write(how: &str, texture: This) {
    if wanted().is_empty() {
        return;
    }
    let calls = CALLS.fetch_add(1, Ordering::Relaxed) + 1;
    if calls == 1 || calls.is_multiple_of(SAID) {
        let count = COUNT.lock().unwrap_or_else(|e| e.into_inner());
        let seen: Vec<String> = count
            .iter()
            .map(|((w, h, f), n)| format!("{w}x{h}f{f}={n}"))
            .collect();
        let kinds: Vec<String> = wanted().iter().map(|(w, h, f)| format!("{w}x{h}f{f}")).collect();
        tracing::info!(
            calls,
            textures = count.len(),
            seen = %seen.join(", "),
            watched = %kinds.join(", "),
            how,
            "the texture write hook is called (VICTORY_LOG_TEX_WRITES)"
        );
    }
    let Some((w, h, f)) = crate::resource::texture_kind(texture) else {
        return;
    };
    let kinds = wanted();
    if kinds.is_empty() || !kinds.contains(&(w, h, f)) {
        return;
    }
    let n = {
        let mut count = COUNT.lock().unwrap_or_else(|e| e.into_inner());
        match count.iter_mut().find(|(k, _)| *k == (w, h, f)) {
            Some((_, n)) => {
                *n += 1;
                *n
            }
            None => {
                count.push(((w, h, f), 1));
                1
            }
        }
    };
    if n <= 16 || n.is_multiple_of(64) {
        tracing::info!(
            kind = %format!("{w}x{h}f{f}"),
            at = %format!("{:#x}", texture as usize),
            writes = n,
            how,
            "a texture of a kind watched is written (VICTORY_LOG_TEX_WRITES)"
        );
    }
}
