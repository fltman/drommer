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

### Swedish, DictationTranscriber (Apple), 2026-11-25

| Voice | Turns | WER | Time to text, median | p95 |
|---|---:|---:|---:|---:|
| Alva (sv-SE), 180 wpm | 4 | 5.3 % (4/75) | 196 ms | 435 ms |
| Alva (sv-SE), 230 wpm | 3 | 6.7 % (5/75) | 202 ms | 232 ms |

With `.shortDictation` every turn came back empty (only volatile results, no final one, when a turn ends); with `.longDictation` and the last volatile result standing in when no final one comes, it works. Its own errors: "vant" → "van", "och" → "om"; the rest are lost at the 8 s cut.

### Cutting long turns: hard at 8 s, or at the quietest moment (2026-11-25)

A turn without a pause is cut at 8 s. The alternative cuts at the quietest stretch of `quietLength` ms in the last 2 s before the limit and starts the next turn with the rest. Same recordings, Apple engines:

| Voice | Hard 8 s | Quietest 30 ms | Quietest 80 ms | **Quietest 120 ms** | Quietest 200 ms |
|---|---:|---:|---:|---:|---:|
| Alva, 180 wpm | 5.3 % | 10.7 % | 5.3 % | **5.3 %** | 6.7 % |
| Alva, 230 wpm | 6.7 % | 2.7 % | 4.0 % | **2.7 %** | 2.7 % |
| Daniel, 180 wpm | 6.1 % | 4.9 % | 2.4 % | **4.9 %** | 4.9 % |
| Daniel, 230 wpm | 7.3 % | 3.7 % | 3.7 % | **3.7 %** | 3.7 % |
| Mean | 6.4 % | 5.5 % | 3.9 % | **4.2 %** | 4.5 % |

Time to text didn't change with the cut (medians 120–270 ms, varying run to run more than between settings). A 30 ms window sometimes lands in the closure inside a word ("sitt", "låt | oss") and splits it; 80–120 ms finds pauses between words. **The default is now the quietest 120 ms** (no case worse than the hard cut). The sample is small (75–82 words, synthetic voices); measure again with Anders's own recorded voice before calling it settled.

### Earlier notes

Apple's Swedish dictation model turned out to be installed already (the first check read SpeechTranscriber's installed list by mistake; Anders said yes to the download, and `speech-bench install-apple sv-SE` found nothing to fetch). Jämmer's turn route isn't built yet; KB-Whisper and Pianissimo aren't installed in Jämmer on this Mac (a download needs Anders's yes). KB-Whisper small measured 1.7 % WER on Swedish in Jämmer (file transcription, `jammer-native/docs/TRANSCRIPTION.md`).
