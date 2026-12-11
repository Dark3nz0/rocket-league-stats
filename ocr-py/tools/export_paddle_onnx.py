"""Export the PaddleOCR detection and recognition models used by the paddleocr engine to ONNX (models/onnx/).

Run once in an environment that has paddleocr and paddle2onnx (the paddleocr engine must have run before so the models are cached).
The paddle_onnx engine then reads the same models with onnxruntime only, which works inside the Linux arm64 Docker image
where Paddle itself segfaults. The output is git-ignored (about 140 MB)."""
from __future__ import annotations
import subprocess
import sys
from pathlib import Path

import yaml

OUT = Path(__file__).resolve().parent.parent / "models" / "onnx"
CACHE = Path.home() / ".paddlex" / "official_models"
MODELS = {"det": "PP-OCRv6_medium_det", "rec": "PP-OCRv6_medium_rec"}


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    for kind, name in MODELS.items():
        src = CACHE / name
        if not src.exists():
            print(f"missing {src}: run the paddleocr engine once first", file=sys.stderr)
            return 1
        subprocess.run(["paddle2onnx", "--model_dir", str(src), "--model_filename", "inference.json",
                        "--params_filename", "inference.pdiparams", "--save_file", str(OUT / f"{kind}.onnx")], check=True)
    cfg = yaml.safe_load((CACHE / MODELS["rec"] / "inference.yml").read_text())
    chars = cfg["PostProcess"]["character_dict"]
    (OUT / "rec_keys.txt").write_text("\n".join(chars) + "\n", encoding="utf-8")
    print("exported to", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
