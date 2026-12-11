# ocr-py: local OCR reader

A scoreboard reader that runs on this machine with a Python OCR library: no API key, no cost per photo. It is an
alternative to the Claude vision reader (`ClaudeVisionReader`), measured on the same labeled photos. The backend reaches it
through `PythonOcrReader` (reader code `PYTHON_OCR`), see "Running as a service" below.

## How it is built (swap the OCR library in one place)

```
photo -> OcrEngine.read() -> [TextBox] -> parser.parse() -> draft JSON (same shape as the backend draft)
         ^ strategy: one class per library     ^ knows scoreboards, knows nothing about OCR libraries
```

- `ocr_engine/engines/base.py`: the `OcrEngine` interface (image path in, text boxes out).
- `ocr_engine/engines/paddle.py`, `rapid.py`, `easy.py`: PaddleOCR, RapidOCR (same models through ONNX Runtime, light install) and EasyOCR (PyTorch). Install one per virtualenv.
- `ocr_engine/engines/registry.py`: name -> class. Pick with `OCR_ENGINE=<name>` or `--engine`.
- `ocr_engine/parser.py`: rows, columns, sides, MVP and bot rules. English and Spanish headers.

**To try another library** (EasyOCR, RapidOCR, Tesseract, ...): add one class implementing `OcrEngine.read`, add one line in
`registry.py`, run the evaluation. The parser and the evaluation do not change.

The backend already has the same idea at the next level: `ScreenshotReader` (Claude vision today). A future
`PythonOcrReader` there would call this package (CLI or a small HTTP service) and nothing else would change.

## Run it

```
python3 -m venv ocr-py/.venv && ocr-py/.venv/bin/pip install -r ocr-py/requirements.txt paddlepaddle paddleocr onnxruntime   # about 1 GB, models download on first run
# other engines: use their own venv and install rapidocr_onnxruntime (small) or easyocr (PyTorch), then add --engine rapidocr|easyocr (or OCR_ENGINE)
cd ocr-py && .venv/bin/python -m ocr_engine.cli ../legacy/data/screenshots/<photo>.jpg
python3 scripts/ocr_eval.py --reader-cmd "ocr-py/.venv/bin/python -W ignore -m ocr_engine.cli"   # accuracy on the labeled photos, no token cost
cd ocr-py && .venv/bin/python -m unittest discover -s tests -t .
```

## What the text cannot give, and the rule used instead

| Field | Rule |
|---|---|
| team score | goals of the team's rows (equal to the score in all 18 labeled photos) |
| winner / MVP | the team under the GANADOR / WINNER label; MVP = its top points (matched all 18 labeled photos) |
| bot | name is in `ocr_engine/bot_names.txt` (the AI icon is not text) |
| mode | rows per team |
| overtime | not readable, left to the person |

## Measurements on `legacy/data/final.csv` (277 photos; tuned on 184 "dev" photos, scored on 93 held-out photos the tuning never saw)

Every third photo (by name) is held out. Names, bot names and recurring UI texts are learned from the dev photos only.
Raw OCR output of each engine is cached (`tools/cache_boxes.py`), so a parser change is scored in seconds (`tools/tune.py`).

| Engine | Start (holdout cells) | After 10 rounds (dev / holdout cells) | Fully correct photos (holdout) | Cost |
|---|---|---|---|---|
| PaddleOCR (`es`) | 92.9% | 99.0% / 99.0% (with the digit model) | 88 of 93 (95%) | none, about 13 s per photo on CPU |
| RapidOCR | 82.0% | 95.8% / 96.8% (with the digit model) | 59 of 93 (63%) | none, about 1 s per photo |
| EasyOCR (3x upscale) | 44.2% | 48.5% / 44.2% at 1x; about 82% / 66% on a 40-photo sample at 3x (not yet cached for all 277) | 0 | none, about 7 s per photo at 3x |
| Claude vision (reference, 18 photos only) | | 99.8% | 16 of 18 | about $0.28 per 18 photos |

Rounds (what changed, kept or rejected):
1. Names: skip icon glyphs ("AI", stars), an AI icon marks a bot, anyone not a known human is a bot. PaddleOCR 92.9 -> 95.8.
2. Fuzzy team and column titles ("HAZUL" is AZUL). 95.8 -> 97.4.
3. Straighten tilted photos from the slope of the header line, so names pair with their own numbers. 97.4 -> 98.0.
4. Letters that look like digits (l, I, O, S) read as digits. RapidOCR 90.5 -> 91.2.
5. Preprocessing on RapidOCR (2x, 1.5x, contrast): all worse, rejected.
6. Column positions from number clusters when titles are unreadable: no change, kept as a safety net.
7. EasyOCR upscale 2x: 30.9% -> 64.3% (sample holdout). Kept.
8. EasyOCR 3x (65.6%) kept; lower detector thresholds rejected.
9. PaddleOCR upscale 2x: no gain (96.6% vs 97.1%), rejected.
10. Combining engines by weighted vote per cell, with unread cells counting as no vote: same accuracy as PaddleOCR alone (98.0%) but gives a per-row certainty.

11. Header found from the title line even when the team word is missing or glued to a name; own goals via the big team score when readable and plausible. PaddleOCR 98.0 -> 98.8.
12. Perspective: a median slope of the header lines (one number per photo). Interpolating the slope between headers and leaning the columns were tested and made it worse (98.3%), so they are not used. PaddleOCR 98.8 -> 99.0.
13. Second read of unread cells: the parser says where on the photo a digit should be, the engine reads that cropped, 4x enlarged cell with a digit-only pass (`ocr_engine/reread.py`). PaddleOCR +4 fully correct photos on dev; RapidOCR 92.5% -> 96.1% of cells and 19% -> 49% of photos on holdout. Not measured for EasyOCR yet.
14. C-17: unread cells filled from a second engine (`fill_unread`, `--fallback`): +1 fully correct holdout photo for PaddleOCR + RapidOCR.
15. C-19: digit model trained on this game's cells (`finetune/train_digits.py`, `models/digits.onnx`): 99.6% exact on 3275 held-out crops vs 80.5% for the stock PaddleOCR recogniser. Used as a second opinion on every cell (replaces a read only when it disagrees and is at least 90% sure; fills unread cells at 50%). RapidOCR holdout cells 92.5% -> 96.8% (18 -> 59 fully correct photos); PaddleOCR 99.0% (86 -> 88 fully correct). Needs `onnxruntime`; the CLI skips it when missing or with `--no-digits`. PaddleOCR's own recogniser fine-tune (`finetune/run.sh`, `finetune/rec_cells.yml`) is ready but runs at about 1 sample/s on this Mac's CPU, so it is left for a GPU machine (C-20).

What is left in PaddleOCR (about 1% of cells: the most tilted photos, where rows pair with the wrong name, plus a few missed digits and own goals): a whole team header not found in a few photos, own goals (the team score is
higher than the goals of its rows), and a few misreads of small digits. Suspected typos in `final.csv` where PaddleOCR and
RapidOCR agree with each other against it: see `docs/TASKS.md` C-16.

## Running as a service (PYTHON_OCR reader)

`server.py` exposes `POST /read` (raw image bytes) and `GET /health`. The backend `PythonOcrReader`
(`app.screenshots.reader=PYTHON_OCR,...`) calls it and logs the review flags. With
`APP_SCREENSHOT_PYTHON_OCR_REJECT_REVIEW=true`, flagged readings fall through to the next reader (for example CLAUDE_VISION).

Docker: export the models once (`python tools/export_paddle_onnx.py`, needs paddleocr and paddle2onnx and a prior paddleocr run; writes git-ignored `models/onnx/`, about 140 MB),
then `docker compose --profile ocr up --build ocr`. The image runs the `paddle_onnx` engine (Paddle models through onnxruntime) because Paddle itself
segfaults during prediction on Linux arm64. Holdout: paddle_onnx 98.5% cells, 89% photos fully right; paddleocr 99.0% / 92%; rapidocr 96.8% / 63%.

Tested and rejected: homography (perspective) correction from the header grid lowered accuracy (holdout 98.0% vs 98.5%), same outcome as the earlier keystone attempt.
