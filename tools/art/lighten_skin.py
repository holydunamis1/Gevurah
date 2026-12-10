"""Lift the boxer's very dark skin in the detail atlas (brown pixels only; shorts and gloves untouched).
Usage: lighten_skin.py atlas_in.jpg atlas_out.jpg [gain]"""
import sys
import cv2, numpy as np
im = cv2.imread(sys.argv[1]).astype(np.float32)
gain = float(sys.argv[3]) if len(sys.argv) > 3 else 1.45
b, g, r = im[..., 0], im[..., 1], im[..., 2]
lum = (r + g + b) / 3
skin = (r > g) & (g >= b * 0.9) & (r - b > 18) & (lum < 125) & (lum > 20)
w = cv2.GaussianBlur(skin.astype(np.float32), (3, 3), 0)[..., None]
lift = np.clip(im * np.array([gain * 0.96, gain * 1.0, gain * 1.08]), 0, 255)  # BGR: a touch warmer
out = lift * w + im * (1 - w)
cv2.imwrite(sys.argv[2], out.astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 92])
print('skin px', int(skin.sum()))
