//! The C interface, as the app calls it. What needs the models runs only where `DZ_ASR_MODELS` names a folder with them
//! (scripts/asr/fetch-models.sh); CI sets it.
use dz_asr::*;
use std::ffi::{CStr, CString, c_char};
use std::path::PathBuf;
use std::ptr::{null, null_mut};

const SAID: &str = "टेलीविज़न रिपोर्टों में प्लांट से निकलने वाला सफ़ेद धुआं दिखाया गया है.";

fn models() -> Option<PathBuf> {
    std::env::var_os("DZ_ASR_MODELS").map(PathBuf::from)
}

fn path(name: &str) -> CString {
    CString::new(models().unwrap().join(name).to_str().unwrap()).unwrap()
}

/// 16-bit mono sound at 16 kHz.
fn wav(name: &str) -> Vec<f32> {
    let bytes = std::fs::read(name).unwrap();
    let at = bytes.windows(4).position(|w| w == b"data").unwrap() + 8;
    bytes[at..]
        .as_chunks()
        .0
        .iter()
        .map(|&b| i16::from_le_bytes(b) as f32 / 32768.0)
        .collect()
}

fn text(json: *const c_char) -> String {
    assert!(!json.is_null());
    unsafe { CStr::from_ptr(json) }.to_str().unwrap().to_owned()
}

/// The words of `"w":[["text",start,end,join],…]`, joined as the app joins them, and their times.
fn words(json: &str) -> Vec<(String, u32, u32, bool)> {
    let list = &json[json.find("\"w\":[").unwrap() + 5..];
    list.split("[\"")
        .skip(1)
        .map(|w| {
            let (word, rest) = w.split_once("\",").unwrap();
            let rest = &rest[..rest.find(']').unwrap()];
            let parts: Vec<&str> = rest.split(',').collect();
            (
                word.to_owned(),
                parts[0].parse().unwrap(),
                parts[1].parse().unwrap(),
                parts[2] == "true",
            )
        })
        .collect()
}

fn joined(words: &[(String, u32, u32, bool)]) -> String {
    let mut out = String::new();
    for (word, _, _, join) in words {
        if !join && !out.is_empty() {
            out.push(' ');
        }
        out.push_str(word);
    }
    out
}

unsafe fn hindi_model() -> *mut DzModel {
    let (asr, vad, par) = (
        path("hi-mr-ur.tzf"),
        path("silero_vad.onnx"),
        path("tinypar.tpar"),
    );
    let model = unsafe { dz_asr_model_open(asr.as_ptr(), vad.as_ptr(), par.as_ptr(), 1) };
    assert!(!model.is_null());
    model
}

#[test]
fn null_is_answered_everywhere() {
    unsafe {
        assert!(dz_asr_helpers_open(null(), null()).is_null());
        assert!(dz_asr_listen(null_mut(), null(), 0).is_null());
        dz_asr_helpers_close(null_mut());
        assert!(dz_asr_model_open(null(), null(), null(), 1).is_null());
        assert!(dz_asr_file_new(null(), null(), 0, null()).is_null());
        assert!(dz_asr_file_next(null_mut()).is_null());
        dz_asr_file_free(null_mut());
        assert!(dz_asr_live_new(null(), null()).is_null());
        assert!(dz_asr_live_push(null_mut(), null(), 0).is_null());
        assert!(dz_asr_live_finish(null_mut()).is_null());
        dz_asr_live_free(null_mut());
        dz_asr_model_close(null_mut());
    }
}

#[test]
fn a_file_that_is_missing_or_no_model_opens_nothing() {
    let missing = CString::new("/nowhere/x").unwrap();
    let other = CString::new("Cargo.toml").unwrap();
    unsafe {
        for p in [&missing, &other] {
            assert!(dz_asr_helpers_open(p.as_ptr(), p.as_ptr()).is_null());
            assert!(dz_asr_model_open(p.as_ptr(), p.as_ptr(), null(), 1).is_null());
        }
    }
}

#[test]
fn hears_speech_and_its_language() {
    if models().is_none() {
        return;
    }
    let (vad, lid) = (path("silero_vad.onnx"), path("tinylid.bin"));
    let sound = wav("tests/data/hi.wav");
    unsafe {
        let helpers = dz_asr_helpers_open(vad.as_ptr(), lid.as_ptr());
        assert!(!helpers.is_null());
        let heard = text(dz_asr_listen(helpers, sound.as_ptr(), sound.len()));
        assert!(heard.starts_with("{\"ms\":"), "{heard}");
        let ms: u32 = heard[6..heard.find(',').unwrap()].parse().unwrap();
        assert!((3000..=5200).contains(&ms), "{heard}");
        assert!(heard.contains("\"g\":[[\"hi\",0.8"), "{heard}");

        // Silence and broken samples: no speech, no language, no crash.
        for quiet in [vec![0.0f32; 96_000], vec![f32::NAN; 32_000], vec![]] {
            assert_eq!(
                text(dz_asr_listen(helpers, quiet.as_ptr(), quiet.len())),
                "{\"ms\":0,\"g\":[]}"
            );
        }
        dz_asr_helpers_close(helpers);
    }
}

#[test]
fn writes_a_recording_piece_by_piece() {
    if models().is_none() {
        return;
    }
    let sound = wav("tests/data/hi.wav");
    unsafe {
        let model = hindi_model();
        let file = dz_asr_file_new(model, sound.as_ptr(), sound.len(), c"hi".as_ptr());
        // The recording keeps the model alive.
        dz_asr_model_close(model);
        let (mut all, mut last) = (Vec::new(), String::new());
        loop {
            let next = text(dz_asr_file_next(file));
            if next.is_empty() {
                break;
            }
            last = next;
            all.extend(words(&last));
        }
        dz_asr_file_free(file);
        assert_eq!(joined(&all), SAID);
        assert!(all.windows(2).all(|w| w[0].1 <= w[1].1), "{all:?}");
        assert!(
            all.iter()
                .all(|w| w.1 <= w.2 && w.2 as usize <= sound.len() / 16 + 1000),
            "{all:?}"
        );
        assert!(last.starts_with("{\"p\":1,"), "{last}");
    }
}

#[test]
fn writes_nothing_for_silence_or_an_unknown_language() {
    if models().is_none() {
        return;
    }
    let quiet = vec![0.0f32; 96_000];
    unsafe {
        let model = hindi_model();
        let file = dz_asr_file_new(model, quiet.as_ptr(), quiet.len(), c"hi".as_ptr());
        assert!(!file.is_null());
        // The end, and no failure; also when asked again.
        assert_eq!(text(dz_asr_file_next(file)), "");
        assert_eq!(text(dz_asr_file_next(file)), "");
        dz_asr_file_free(file);
        assert!(dz_asr_file_new(model, quiet.as_ptr(), quiet.len(), c"ta".as_ptr()).is_null());
        assert!(dz_asr_live_new(model, c"ta".as_ptr()).is_null());
        dz_asr_model_close(model);
    }
}

#[test]
fn hears_speech_as_it_is_said() {
    if models().is_none() {
        return;
    }
    let sound = wav("tests/data/hi.wav");
    unsafe {
        let model = hindi_model();
        let live = dz_asr_live_new(model, c"hi".as_ptr());
        dz_asr_model_close(model);
        let (mut finished, mut opens) = (Vec::new(), 0);
        for piece in sound.chunks(1600) {
            let json = text(dz_asr_live_push(live, piece.as_ptr(), piece.len()));
            opens += usize::from(!json.ends_with("\"open\":\"\"}"));
            finished.extend(words(&json));
        }
        let json = text(dz_asr_live_finish(live));
        finished.extend(words(&json));
        assert!(json.ends_with("\"open\":\"\"}"), "{json}");
        dz_asr_live_free(live);
        assert!(opens > 3, "words show while they are said");
        let (said, heard) = (SAID.trim_end_matches('.'), joined(&finished));
        assert_eq!(heard.trim_end_matches(['.', ' ']), said);
    }
}

/// A long dictation must not grow without end. Slow: `cargo test --release -- --ignored`. How many words come out says
/// nothing here: the engine takes a sentence said twice in a row for its own echo and drops it.
#[test]
#[ignore]
fn two_minutes_of_speech_stay_small() {
    if models().is_none() {
        return;
    }
    let sound = wav("tests/data/hi.wav");
    let used = || -> usize {
        let status = std::fs::read_to_string("/proc/self/status").unwrap();
        let line = status.lines().find(|l| l.starts_with("VmRSS")).unwrap();
        line.split_whitespace()
            .nth(1)
            .unwrap()
            .parse::<usize>()
            .unwrap()
            / 1024
    };
    unsafe {
        let model = hindi_model();
        let live = dz_asr_live_new(model, c"hi".as_ptr());
        let (mut finished, mut early) = (0, 0);
        for round in 0..24 {
            for piece in sound.chunks(1600) {
                finished += words(&text(dz_asr_live_push(live, piece.as_ptr(), piece.len()))).len();
            }
            if round == 7 {
                early = used();
            }
        }
        dz_asr_live_free(live);
        dz_asr_model_close(model);
        assert!(
            finished > 100,
            "words are finished all along, not only at the end: {finished}"
        );
        assert!(
            used() < early + 20,
            "{early} MB early on, {} MB at the end",
            used()
        );
        assert!(used() < 200, "{} MB", used());
    }
}
