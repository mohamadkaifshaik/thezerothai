//! The few shapes of JSON the interface answers with.
use std::fmt::Write;
use tinyasr::Word;

/// `text` as a JSON string.
pub fn string(out: &mut String, text: &str) {
    out.push('"');
    for c in text.chars() {
        match c {
            '"' | '\\' => out.extend(['\\', c]),
            '\n' => out.push_str("\\n"),
            c if c < ' ' => write!(out, "\\u{:04x}", c as u32).unwrap(),
            c => out.push(c),
        }
    }
    out.push('"');
}

/// `[["text",startMs,endMs,join],…]`.
pub fn words(out: &mut String, words: &[Word]) {
    out.push('[');
    for (i, w) in words.iter().enumerate() {
        out.push_str(if i == 0 { "[" } else { ",[" });
        string(out, &w.text);
        write!(
            out,
            ",{},{},{}]",
            ms(w.start),
            ms(w.end.max(w.start)),
            w.join
        )
        .unwrap();
    }
    out.push(']');
}

fn ms(seconds: f32) -> u32 {
    (seconds.max(0.0) * 1000.0).round() as u32
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn text_is_escaped_and_times_are_whole_milliseconds() {
        let word = |text: &str, start, end, join| Word {
            text: text.into(),
            start,
            end,
            join,
        };
        let mut out = String::new();
        words(
            &mut out,
            &[
                word("\"ना\"\\", 0.32, 0.7604, false),
                word("\n\n", 0.8, 0.1, true),
                word("\u{1}", -1.0, 0.0, false),
            ],
        );
        assert_eq!(
            out,
            r#"[["\"ना\"\\",320,760,false],["\n\n",800,800,true],["\u0001",0,0,false]]"#
        );
    }
}
