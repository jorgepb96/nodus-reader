# Kokoro Chinese pronunciation data

`generate.py` builds `NodusReader/Resources/KokoroChinese/ChinesePinyin.txt` (syllable to
IPA, character readings and words) and `ChinesePolyphones.bin` (g2pM's network as 16-bit
floats). `ChineseG2P` reads both. They only change if a source below changes.

```bash
python3.12 -m venv venv
venv/bin/pip install "misaki[zh]==0.9.4" pypinyin==0.56.0 g2pM numpy
# Unihan_Readings.txt from https://www.unicode.org/Public/17.0.0/ucd/Unihan.zip
# train.sent, train.lb, dev.sent and dev.lb from github.com/kakaobrain/g2pM, folder data/
venv/bin/python generate.py <data folder> Unihan_Readings.txt ../../NodusReader/Resources/KokoroChinese
```

Sources and full licences are in `ChinesePinyinNotice.txt`, next to the data. The words
come from pypinyin's phrase table (MIT; its authors cite public dictionaries as references) and
from a short list written for this project, which wins. Do not add word lists without a licence.

Measured on 2026-12-30:

- Readings of a marked polyphone in g2pM's test set (10,254 sentences): pypinyin's
  dictionaries 88 %, network 97.3 % (the Swift version gives the same figure as the original), network
  with the bundled words 97.2 %.
- Audio synthesized by the app on a Mac, transcribed with Whisper large-v3-turbo and compared
  by pinyin: 0.6 % of syllables differ over 7 voices and 11 sentences. `zf_xiaoni` misses
  51 % with Kokoro's own Python pipeline and is not offered.
- Kokoro 1.1-zh was equally intelligible on a small sample (3 voices, 5 sentences each), but
  needs its own Core ML conversion and a second download, so 1.0 was kept.
