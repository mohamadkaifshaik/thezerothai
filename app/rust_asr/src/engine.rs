//! What the interface hands out: the engine's objects with a place for their last answer.
use crate::json;
use std::ffi::CString;
use std::fmt::Write;
use std::sync::Arc;
use tinyasr::{Event, Files, Models, Options, Session, Transcription, Word, lid};

const SAMPLES_PER_MS: usize = 16;

/// Samples the engine can work with, whatever the decoder made.
fn clean(pcm: &[f32]) -> Vec<f32> {
    pcm.iter()
        .map(|&x| {
            if x.is_finite() {
                x.clamp(-1.0, 1.0)
            } else {
                0.0
            }
        })
        .collect()
}

/// Finds speech and tells its language.
pub struct DzHelpers {
    detector: lid::Model,
    pub(crate) said: CString,
}

impl DzHelpers {
    pub(crate) fn load(vad: &[u8], detector: &[u8]) -> Option<DzHelpers> {
        let mut detector = lid::Model::from_bytes(detector).ok()?;
        detector.set_vad(vad).ok()?;
        Some(DzHelpers {
            detector,
            said: CString::default(),
        })
    }

    pub(crate) fn listen(&self, pcm: &[f32]) -> String {
        // Music, noise and silence say nothing about a language, so only the speech goes to the detector.
        let speech = self.detector.speech(&clean(pcm)).unwrap_or_default();
        let mut out = format!("{{\"ms\":{},\"g\":[", speech.len() / SAMPLES_PER_MS);
        if !speech.is_empty() {
            let guesses = self.detector.predict(&speech, lid::Mode::Fast);
            for (i, (code, sure)) in self.detector.top(&guesses, 5).into_iter().enumerate() {
                out.push_str(if i == 0 { "[" } else { ",[" });
                json::string(&mut out, code);
                write!(out, ",{sure:.3}]").unwrap();
            }
        }
        out.push_str("]}");
        out
    }
}

/// A language pack, ready to use. Shared, so that it may be closed while something made from it still runs.
pub struct DzModel(Arc<Models>);

impl DzModel {
    pub(crate) fn load(
        asr: &[u8],
        vad: &[u8],
        par: Option<&[u8]>,
        threads: u32,
    ) -> Option<DzModel> {
        let mut models = Models::load(Files { asr, vad }).ok()?;
        models.set_para(par).ok()?;
        models.set_threads(threads as usize);
        Some(DzModel(Arc::new(models)))
    }

    /// Whether the pack writes `lang`, by exactly that name. The engine would also take a language for one of its
    /// variants; which one is the app's choice (`speech_languages.dart`).
    fn knows(&self, lang: &str) -> bool {
        self.0.langs().contains(&lang)
    }

    /// The models for as long as the returned `Arc` lives.
    ///
    /// # Safety
    /// The reference must be dropped before the `Arc`: keep it in a field declared before the one of the `Arc`.
    unsafe fn lend(&self) -> (&'static Models, Arc<Models>) {
        let keep = Arc::clone(&self.0);
        (unsafe { &*Arc::as_ptr(&keep) }, keep)
    }
}

/// A recording that is being written down.
pub struct DzFile {
    work: Transcription<'static>,
    _models: Arc<Models>, // after `work`, which borrows from it
    pub(crate) said: CString,
}

impl DzFile {
    pub(crate) fn new(model: &DzModel, pcm: &[f32], lang: &str) -> Option<DzFile> {
        if !model.knows(lang) {
            return None;
        }
        let (models, _models) = unsafe { model.lend() };
        let mut work = Transcription::new(models, lang, tinyasr::DEFAULT_BEAM).ok()?;
        work.push(&clean(pcm));
        work.finish();
        Some(DzFile {
            work,
            _models,
            said: CString::default(),
        })
    }

    /// Empty at the end, so that the end is never taken for a failure or a failure for the end.
    pub(crate) fn next(&mut self) -> String {
        let Some(words) = self.work.next() else {
            return String::new();
        };
        // The last piece ends where the speech does, not where the recording does.
        let done = match self.work.position() / self.work.duration().max(f32::MIN_POSITIVE) {
            part if part < 0.995 => format!("{part:.2}"),
            _ => "1".into(),
        };
        let mut out = format!("{{\"p\":{done},\"w\":");
        json::words(&mut out, &words);
        out.push('}');
        out
    }
}

/// Speech that is being said.
pub struct DzLive {
    session: Session<'static>,
    _models: Arc<Models>, // after `session`, which borrows from it
    open: String,
    pub(crate) said: CString,
}

impl DzLive {
    pub(crate) fn new(model: &DzModel, lang: &str) -> Option<DzLive> {
        if !model.knows(lang) {
            return None;
        }
        let (models, _models) = unsafe { model.lend() };
        // A phone or a browser tab does other things as well.
        let options = Options {
            low_cpu: true,
            clock: clock(),
            ..Options::default()
        };
        let session = Session::new(models, lang, options).ok()?;
        Some(DzLive {
            session,
            _models,
            open: String::new(),
            said: CString::default(),
        })
    }

    pub(crate) fn push(&mut self, pcm: &[f32]) -> String {
        let events = self.session.push(&clean(pcm));
        self.told(events)
    }

    pub(crate) fn finish(&mut self) -> String {
        let events = self.session.finish();
        self.open.clear();
        self.told(events)
    }

    fn told(&mut self, events: Vec<Event>) -> String {
        let mut last: Vec<Word> = Vec::new();
        for event in events {
            match event {
                Event::Commit(words) => last.extend(words),
                Event::Partial { open, tail } => {
                    self.open.clear();
                    for word in open.iter().chain(&tail) {
                        if !word.join && !self.open.is_empty() {
                            self.open.push(' ');
                        }
                        self.open.push_str(&word.text);
                    }
                }
                // `Replace` would rewrite the words already given, for the sake of paragraphs.
                Event::Replace(_) | Event::Eou { .. } => {}
            }
        }
        let mut out = String::from("{\"w\":");
        json::words(&mut out, &last);
        out.push_str(",\"open\":");
        json::string(&mut out, &self.open);
        out.push('}');
        out
    }
}

/// The engine spaces its work by how long it takes. It has a clock of its own, except in a browser.
#[cfg(not(target_arch = "wasm32"))]
fn clock() -> Option<Box<dyn Fn() -> f64>> {
    None
}

#[cfg(target_arch = "wasm32")]
fn clock() -> Option<Box<dyn Fn() -> f64>> {
    #[link(wasm_import_module = "env")]
    unsafe extern "C" {
        /// Seconds, never backwards.
        fn dz_asr_now() -> f64;
    }
    Some(Box::new(|| unsafe { dz_asr_now() }))
}
