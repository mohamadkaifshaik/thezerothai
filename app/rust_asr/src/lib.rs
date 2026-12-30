//! Speech to text on the device: a small C interface over the `tinyasr` engine, for the Android app (`libdz_asr.so`,
//! called through dart:ffi) and the web app (`dz_asr.wasm`, called by `app/web/asr_worker.js`).
//!
//! The rules of every function here:
//! - Sound is mono, 16 kHz, 32-bit float. A value that is not a number counts as silence; one beyond [-1, 1] is cut.
//! - Text comes back as UTF-8 JSON ending in a zero byte. It belongs to the object it came from and is valid until the
//!   next call with that object.
//! - NULL is accepted everywhere and answered with NULL. A failure, a panic included, is NULL too. No reason is given
//!   and nothing is logged: neither sound nor text may end up in a log.
//! - An object is used by one thread at a time.
//!
//! `README.md` beside this crate explains how it is built, tested and brought up to date.
#![warn(missing_docs)]

mod engine;
mod json;

pub use engine::{DzFile, DzHelpers, DzLive, DzModel};

use std::ffi::{CStr, CString, c_char};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::ptr::{null, null_mut};

/// `work`, or nothing when it panics.
fn guarded<T>(work: impl FnOnce() -> Option<T>) -> Option<T> {
    catch_unwind(AssertUnwindSafe(work)).ok().flatten()
}

fn boxed<T>(work: impl FnOnce() -> Option<T>) -> *mut T {
    guarded(work).map_or(null_mut(), |made| Box::into_raw(Box::new(made)))
}

/// Frees what [`boxed`] made.
///
/// # Safety
/// `object` is NULL or came from `boxed` and is not used again.
unsafe fn unboxed<T>(object: *mut T) {
    if !object.is_null() {
        guarded(|| {
            drop(unsafe { Box::from_raw(object) });
            Some(())
        });
    }
}

/// # Safety
/// `at` is NULL or points to `n` values that stay as they are during the call.
unsafe fn slice<'a, T>(at: *const T, n: usize) -> &'a [T] {
    if at.is_null() || n == 0 {
        &[]
    } else {
        unsafe { std::slice::from_raw_parts(at, n) }
    }
}

/// # Safety
/// `at` is NULL or a string that ends in a zero byte.
unsafe fn string<'a>(at: *const c_char) -> Option<&'a str> {
    if at.is_null() {
        None
    } else {
        unsafe { CStr::from_ptr(at) }.to_str().ok()
    }
}

/// Runs `work` on `object` and keeps its text in `kept`, where the caller may read it until the next call.
///
/// # Safety
/// `object` is NULL or a live object used by this thread alone.
unsafe fn answer<T>(
    object: *mut T,
    kept: impl FnOnce(&mut T) -> &mut CString,
    work: impl FnOnce(&mut T) -> Option<String>,
) -> *const c_char {
    let Some(object) = (unsafe { object.as_mut() }) else {
        return null();
    };
    let Some(said) = guarded(|| CString::new(work(object)?).ok()) else {
        return null();
    };
    let place = kept(object);
    *place = said;
    place.as_ptr()
}

/// Opens the models that find speech (Silero VAD) and tell its language (tinylid), from two unzipped files.
///
/// # Safety
/// Both are NULL or strings that end in a zero byte.
#[cfg(not(target_arch = "wasm32"))]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_helpers_open(
    vad: *const c_char,
    lid: *const c_char,
) -> *mut DzHelpers {
    boxed(|| {
        let (vad, lid) = unsafe { (string(vad)?, string(lid)?) };
        DzHelpers::load(&std::fs::read(vad).ok()?, &std::fs::read(lid).ok()?)
    })
}

/// [`dz_asr_helpers_open`] from bytes in memory.
///
/// # Safety
/// Each pointer is NULL or has as many bytes as is said.
#[cfg(target_arch = "wasm32")]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_helpers_load(
    vad: *const u8,
    vad_n: usize,
    lid: *const u8,
    lid_n: usize,
) -> *mut DzHelpers {
    boxed(|| DzHelpers::load(unsafe { slice(vad, vad_n) }, unsafe { slice(lid, lid_n) }))
}

/// How much speech is in the sound, and in which language it seems to be:
/// `{"ms":4120,"g":[["hi",0.82],["mr",0.06]]}`, best first, at most five; none when there is no speech.
///
/// # Safety
/// `helpers` is NULL or open; `pcm` is NULL or has `n` samples.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_listen(
    helpers: *mut DzHelpers,
    pcm: *const f32,
    n: usize,
) -> *const c_char {
    unsafe { answer(helpers, |h| &mut h.said, |h| Some(h.listen(slice(pcm, n)))) }
}

/// # Safety
/// `helpers` is NULL or open, and not used again.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_helpers_close(helpers: *mut DzHelpers) {
    unsafe { unboxed(helpers) }
}

/// Opens a language pack, with the model that finds speech and, unless `par` is NULL, the one that makes paragraphs;
/// all unzipped files. `threads`: how many a recording is worked on with (1 is the caller's own).
///
/// # Safety
/// Each is NULL or a string that ends in a zero byte.
#[cfg(not(target_arch = "wasm32"))]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_model_open(
    asr: *const c_char,
    vad: *const c_char,
    par: *const c_char,
    threads: u32,
) -> *mut DzModel {
    boxed(|| {
        let (asr, vad) = unsafe { (string(asr)?, string(vad)?) };
        let par = match unsafe { string(par) } {
            Some(par) => Some(std::fs::read(par).ok()?),
            None => None,
        };
        DzModel::load(
            &std::fs::read(asr).ok()?,
            &std::fs::read(vad).ok()?,
            par.as_deref(),
            threads,
        )
    })
}

/// [`dz_asr_model_open`] from bytes in memory, on one thread.
///
/// # Safety
/// Each pointer is NULL or has as many bytes as is said.
#[cfg(target_arch = "wasm32")]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_model_load(
    asr: *const u8,
    asr_n: usize,
    vad: *const u8,
    vad_n: usize,
    par: *const u8,
    par_n: usize,
) -> *mut DzModel {
    boxed(|| {
        let par = unsafe { slice(par, par_n) };
        let par = (!par.is_empty()).then_some(par);
        DzModel::load(
            unsafe { slice(asr, asr_n) },
            unsafe { slice(vad, vad_n) },
            par,
            1,
        )
    })
}

/// Lets go of the model. Recordings and live sessions made from it go on.
///
/// # Safety
/// `model` is NULL or open, and not used again.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_model_close(model: *mut DzModel) {
    unsafe { unboxed(model) }
}

/// A recording to write down in the language `lang`, the pack's own code for it. NULL when the pack does not know it.
///
/// # Safety
/// `model` is NULL or open, `pcm` is NULL or has `n` samples, `lang` is NULL or a string that ends in a zero byte.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_file_new(
    model: *const DzModel,
    pcm: *const f32,
    n: usize,
    lang: *const c_char,
) -> *mut DzFile {
    boxed(|| unsafe { DzFile::new(model.as_ref()?, slice(pcm, n), string(lang)?) })
}

/// The next words: `{"p":0.42,"w":[["नमस्ते",320,760,false]]}`. `p` is how much of the recording is done; a word has its
/// text, its start and end in milliseconds, and whether it is written without a space before it (a line break is such a
/// word). An empty text at the end; NULL only when it failed.
///
/// # Safety
/// `file` is NULL or not freed yet.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_file_next(file: *mut DzFile) -> *const c_char {
    unsafe { answer(file, |f| &mut f.said, |f| Some(f.next())) }
}

/// # Safety
/// `file` is NULL or not freed yet, and not used again.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_file_free(file: *mut DzFile) {
    unsafe { unboxed(file) }
}

/// Speech as it is said, in the language `lang`. NULL when the pack does not know it.
///
/// # Safety
/// `model` is NULL or open, `lang` is NULL or a string that ends in a zero byte.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_live_new(
    model: *const DzModel,
    lang: *const c_char,
) -> *mut DzLive {
    boxed(|| unsafe { DzLive::new(model.as_ref()?, string(lang)?) })
}

/// Hears the next samples: `{"w":[words that are final now],"open":"what may still change"}`. The words are as in
/// [`dz_asr_file_next`].
///
/// # Safety
/// `live` is NULL or not freed yet; `pcm` is NULL or has `n` samples.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_live_push(
    live: *mut DzLive,
    pcm: *const f32,
    n: usize,
) -> *const c_char {
    unsafe { answer(live, |l| &mut l.said, |l| Some(l.push(slice(pcm, n)))) }
}

/// Nothing more is said: the words still open, as in [`dz_asr_live_push`].
///
/// # Safety
/// `live` is NULL or not freed yet.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_live_finish(live: *mut DzLive) -> *const c_char {
    unsafe { answer(live, |l| &mut l.said, |l| Some(l.finish())) }
}

/// # Safety
/// `live` is NULL or not freed yet, and not used again.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_live_free(live: *mut DzLive) {
    unsafe { unboxed(live) }
}

/// Room for `n` bytes, 16-byte aligned, that JavaScript fills. NULL when there is none.
#[cfg(target_arch = "wasm32")]
#[unsafe(no_mangle)]
pub extern "C" fn dz_asr_alloc(n: usize) -> *mut u8 {
    match std::alloc::Layout::from_size_align(n.max(1), 16) {
        Ok(room) => unsafe { std::alloc::alloc(room) },
        Err(_) => null_mut(),
    }
}

/// Gives back what [`dz_asr_alloc`] answered for the same `n`.
///
/// # Safety
/// `at` is NULL or came from `dz_asr_alloc(n)`, and is not used again.
#[cfg(target_arch = "wasm32")]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn dz_asr_dealloc(at: *mut u8, n: usize) {
    if let (false, Ok(room)) = (
        at.is_null(),
        std::alloc::Layout::from_size_align(n.max(1), 16),
    ) {
        unsafe { std::alloc::dealloc(at, room) }
    }
}
