#!/usr/bin/env bash
# Fine-tune the PaddleOCR mobile recogniser on the labeled cell crops (C-19). CPU, about an hour for 10 epochs.
#   1. python tools/build_cell_dataset.py          (cuts the crops; paddle venv python)
#   2. bash finetune/run.sh                        (this file)
# Needs: a clone of github.com/PaddlePaddle/PaddleOCR at $PADDLEOCR (default /tmp/PaddleOCR) with its requirements installed in
# the paddle venv, and the pretrained weights PP-OCRv5_mobile_rec_pretrained.pdparams at $PRETRAINED.
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
PADDLEOCR="${PADDLEOCR:-/tmp/PaddleOCR}"
PY="${PY:-/tmp/ocrvenv/v/bin/python}"
CELLS="$HERE/../.cache/cells"
OUT="${OUT:-/tmp/ocrvenv/finetune_out}"
sed "s#CELLS#$CELLS#g; s#/tmp/ocrvenv/finetune_out#$OUT#" "$HERE/rec_cells.yml" > "$OUT.yml" 2>/dev/null || { mkdir -p "$(dirname "$OUT")"; sed "s#CELLS#$CELLS#g; s#/tmp/ocrvenv/finetune_out#$OUT#" "$HERE/rec_cells.yml" > "$OUT.yml"; }
cd "$PADDLEOCR"
"$PY" -W ignore tools/train.py -c "$OUT.yml"
"$PY" -W ignore tools/export_model.py -c "$OUT.yml" -o Global.pretrained_model="$OUT/best_accuracy" Global.save_inference_dir="$OUT/inference"
echo "inference model: $OUT/inference"
