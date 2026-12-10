"""Second look at cells the engine never saw. The parser says where on the original photo a digit should be (`unread`);
this crops there, enlarges it and asks the engine for digits only. A missing digit is mostly a missing detection (small
"0"s and "1"s), and a cropped, enlarged cell is much easier than the whole photo."""
from __future__ import annotations

import re


def reread(draft: dict, image_path: str, engine, half_w: int = 26, half_h: int = 15) -> int:
    """Fills unread cells of `draft` in place from crops. Returns how many cells were filled."""
    import cv2
    todo = [(p, c, xy) for p in draft.get("players", []) for c, xy in (p.get("unread") or {}).items()]
    if not todo or not hasattr(engine, "read_digits"):
        return 0
    img = cv2.imread(image_path)
    h, w = img.shape[:2]
    filled = 0
    for p, col, (x, y) in todo:
        x0, x1 = max(0, int(x - half_w)), min(w, int(x + half_w))
        y0, y1 = max(0, int(y - half_h)), min(h, int(y + half_h))
        if x1 - x0 < 8 or y1 - y0 < 8:
            continue
        crop = cv2.resize(img[y0:y1, x0:x1], None, fx=4, fy=4, interpolation=cv2.INTER_CUBIC)
        crop = cv2.copyMakeBorder(crop, 12, 12, 24, 24, cv2.BORDER_REPLICATE)
        text = (engine.read_digits(crop) or "").strip()
        if re.fullmatch(r"\d{1,3}", text):
            p[col] = int(text)
            del p["unread"][col]
            filled += 1
    return filled
