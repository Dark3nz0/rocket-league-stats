# ocr-py: local OCR reader (EXPERIMENTAL)

A scoreboard reader that runs on this machine with a Python OCR library: no API key, no cost per photo. It is an
experiment to compare against the Claude vision reader (`ClaudeVisionReader`) using the same labeled photos. It is not
connected to the backend yet.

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
python3 -m venv ocr-py/.venv && ocr-py/.venv/bin/pip install -r ocr-py/requirements.txt paddlepaddle paddleocr   # about 1 GB, models download on first run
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

## Measurements (18 labeled photos, same parser, `scripts/ocr_eval.py --reader-cmd`)

| Engine | Fully correct photos | Cells (5 numbers + MVP + bot) | Install | Notes |
|---|---|---|---|---|
| Claude vision (API, for reference) | 16 / 18 | 99.8% | none | about $0.28 per 18 photos |
| PaddleOCR (`es`) | 12 / 18 | 87.5% | about 1 GB | reads headers and digits well, even the Spanish photo's saves; failures are layout |
| RapidOCR (ONNX) | 0 / 18 | 66.8% | about 100 MB | same family, smaller models; drops many lone "0" digits and misreads names |
| EasyOCR | 0 / 18 | 25.2% | PyTorch, about 2 GB | garbles the column titles and small digits; 8 photos not readable at all |

PaddleOCR is the only one close enough to be worth tuning. Failures left in Paddle: a name row mixed up with its subtitle line,
one header not found (all rows of a team lost), subtitles such as PASSENGER PRINCESS read as players. Parser rules for what text
cannot give (team score, winner, MVP, bot, mode) are in the table above.
