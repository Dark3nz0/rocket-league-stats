"""The cut of one scoreboard cell out of the photo; shared by the dataset builder, the digit model and the re-read."""
from __future__ import annotations


def crop(img, x: float, y: float, half_w: int = 26, half_h: int = 15):
    """Crop around (x, y) of the ORIGINAL photo, enlarged 4x with a replicated border. None when it falls off the photo."""
    import cv2
    h, w = img.shape[:2]
    x0, x1, y0, y1 = max(0, int(x - half_w)), min(w, int(x + half_w)), max(0, int(y - half_h)), min(h, int(y + half_h))
    if x1 - x0 < 8 or y1 - y0 < 8:
        return None
    c = cv2.resize(img[y0:y1, x0:x1], None, fx=4, fy=4, interpolation=cv2.INTER_CUBIC)
    return cv2.copyMakeBorder(c, 12, 12, 24, 24, cv2.BORDER_REPLICATE)
