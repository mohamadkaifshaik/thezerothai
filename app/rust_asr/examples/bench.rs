//! Speed, memory and accuracy of one language pack on the device this runs on.
//!
//!     bench <models dir> <pack file> <language> <threads> <clip.wav>...
//!
//! A clip is 16-bit mono at 16 kHz. With a `clip.txt` beside it, which holds what is said, the word error rate is
//! counted too: case and punctuation do not matter, spelling does.
use dz_asr::*;
use std::ffi::{CStr, CString};
use std::time::Instant;

fn wav(name: &str) -> Vec<f32> {
    let bytes = std::fs::read(name).expect(name);
    let at = bytes
        .windows(4)
        .position(|w| w == b"data")
        .expect("a WAV file")
        + 8;
    bytes[at..]
        .as_chunks()
        .0
        .iter()
        .map(|&b| i16::from_le_bytes(b) as f32 / 32768.0)
        .collect()
}

fn plain(text: &str) -> Vec<String> {
    let kept: String = text
        .to_lowercase()
        .chars()
        .map(|c| {
            if "\"'.,;:?!()-–—“”‘’।॥۔،؟。？！、".contains(c) {
                ' '
            } else {
                c
            }
        })
        .collect();
    kept.split_whitespace().map(str::to_owned).collect()
}

/// Words to change, add or drop to get from `a` to `b`.
fn distance(a: &[String], b: &[String]) -> usize {
    let mut row: Vec<usize> = (0..=b.len()).collect();
    for (i, x) in a.iter().enumerate() {
        let mut corner = row[0];
        row[0] = i + 1;
        for (j, y) in b.iter().enumerate() {
            let next = (row[j + 1] + 1)
                .min(row[j] + 1)
                .min(corner + usize::from(x != y));
            corner = std::mem::replace(&mut row[j + 1], next);
        }
    }
    row[b.len()]
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let [_, dir, pack, lang, threads, clips @ ..] = args.as_slice() else {
        eprintln!("bench <models dir> <pack file> <language> <threads> <clip.wav>...");
        std::process::exit(2);
    };
    let c = |s: String| CString::new(s).unwrap();
    let (asr, vad) = (
        c(format!("{dir}/{pack}")),
        c(format!("{dir}/silero_vad.onnx")),
    );
    let model = unsafe {
        dz_asr_model_open(
            asr.as_ptr(),
            vad.as_ptr(),
            std::ptr::null(),
            threads.parse().unwrap(),
        )
    };
    assert!(!model.is_null(), "{dir}/{pack} does not open");
    let (mut heard, mut worked, mut wrong, mut said) = (0.0, 0.0, 0, 0);
    for clip in clips {
        let sound = wav(clip);
        let start = Instant::now();
        let mut text = String::new();
        unsafe {
            let file =
                dz_asr_file_new(model, sound.as_ptr(), sound.len(), c(lang.clone()).as_ptr());
            assert!(!file.is_null(), "{pack} does not know {lang}");
            loop {
                let next = dz_asr_file_next(file);
                assert!(!next.is_null(), "it failed");
                let next = CStr::from_ptr(next).to_str().unwrap();
                if next.is_empty() {
                    break;
                }
                for word in next.split("[\"").skip(1) {
                    text.push_str(word.split("\",").next().unwrap());
                    text.push(' ');
                }
            }
            dz_asr_file_free(file);
        }
        worked += start.elapsed().as_secs_f64();
        heard += sound.len() as f64 / 16000.0;
        if let Ok(truth) = std::fs::read_to_string(clip.replace(".wav", ".txt")) {
            let truth = plain(&truth);
            wrong += distance(&truth, &plain(&text));
            said += truth.len();
        }
        println!("{clip}: {text}");
    }
    let status = std::fs::read_to_string("/proc/self/status").unwrap_or_default();
    let peak = status
        .lines()
        .find(|l| l.starts_with("VmHWM"))
        .unwrap_or("VmHWM: ?");
    println!(
        "{pack} {lang}, {threads} thread(s): {heard:.0} s of sound in {worked:.1} s, {:.1} times real time",
        heard / worked
    );
    println!("{peak}");
    if said > 0 {
        println!(
            "{:.1}% of {said} words wrong",
            100.0 * wrong as f64 / said as f64
        );
    }
}
