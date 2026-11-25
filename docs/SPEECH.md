# Speech: engines and measurements

How Drömmer hears the speaker (PLAN §2.5). Local first; the cloud last, always asking, never the default.

## What this Mac offers (asked of the system, 2026-11-25, macOS 27)

| Engine | Swedish | English |
|---|---|---|
| SpeechTranscriber (Apple, long-form) | not supported | supported, installed |
| DictationTranscriber (Apple, dictation) | `sv_SE` supported and installed | supported, `en_US` installed |

Order (approved by the coordinator 2026-11-25): Apple → Jämmer via `POST /api/v1/transcribe` (KB-Whisper or Pianissimo, both local on this Mac; Jämmer builds the route; 403 `sibling_transcription_off` falls through) → a built-in whisper.cpp + KB-Whisper if needed → the cloud.

## Method

`scripts/speech-bench.sh` (the `speech-bench` tool): an invented talk rendered with a macOS voice to a file (`say -o`, no microphone, no sound), cut into turns by the app's own turn detector, each turn transcribed by one engine; word error rate against the text, and the time from the end of a turn to its text. Synthetic voices at 180 and 230 words per minute, as Jämmer measured.

## Results

### English, SpeechTranscriber (Apple), 2026-11-25

| Voice | Turns | WER | Time to text, median | p95 |
|---|---:|---:|---:|---:|
| Daniel (en-GB), 180 wpm | 4 | 6.1 % (5/82) | 131 ms | 431 ms |
| Daniel (en-GB), 230 wpm | 3 | 7.3 % (6/82) | 138 ms | 201 ms |

Most errors sit at turn boundaries: synthetic speech has no pauses, so the detector cut turns at its 8 s limit in the middle of a sentence, and a word on each side of the cut was lost ("from an", "someone"). Real speech pauses; still, cutting at the quietest point near the limit (instead of exactly at it) is the improvement this points to. Other errors: "stop" → "stock" (twice).

### Swedish

Apple's Swedish dictation model turned out to be installed already (the first check read SpeechTranscriber's installed list by mistake; Anders said yes to the download, and `speech-bench install-apple sv-SE` found nothing to fetch). The first run gave empty text for every turn with the `shortDictation` preset — a fault in how Drömmer reads the results, being traced; no Swedish number yet. Jämmer's turn route isn't built yet. KB-Whisper small measured 1.7 % WER on Swedish in Jämmer (file transcription, `jammer-native/docs/TRANSCRIPTION.md`).
