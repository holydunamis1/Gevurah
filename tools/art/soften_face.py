"""Calm the boxer's painted face: close the bared teeth, lift the heavy scowling brow.
Usage: soften_face.py detail_in.jpg detail_out.jpg"""
import sys
import cv2, numpy as np
im = cv2.imread(sys.argv[1])
H, W = im.shape[:2]
isl = [(0, 130, 190, 260), (640, 190, 800, 310)]  # x0,y0,x1,y1 of the two face islands
region = np.zeros((H, W), np.uint8)
for x0, y0, x1, y1 in isl:
    region[y0:y1, x0:x1] = 255
b, g, r = [im[..., i].astype(int) for i in range(3)]
alive = (r + g + b) > 45
# teeth: bright, low-saturation pixels
teeth = ((np.minimum(np.minimum(r, g), b) > 150) & (np.max(np.stack([r, g, b]), 0) - np.min(np.stack([r, g, b]), 0) < 70) & alive & (region > 0)).astype(np.uint8) * 255
teeth = cv2.dilate(teeth, np.ones((3, 3), np.uint8), iterations=1)
# brow: dark, greyish-brown band
# brow: the dark lid/brow shadow around the eye patch (the eyeball itself is kept)
brow = np.zeros((H, W), np.uint8)
lum = (r + g + b) / 3
yy, xx = np.mgrid[0:H, 0:W]
patch = (xx >= 570) & (xx < 650) & (yy >= 780) & (yy < 812)
eyeball = ((xx - 611) ** 2 + (yy - 803) ** 2) < 11 ** 2
brow = (patch & ~eyeball & alive & (lum < 95)).astype(np.uint8) * 255
out = im.copy()
sk = im[(patch & (lum > 70) & (lum < 120) & alive)]
skin = np.median(sk, 0)
filled = im.copy()
filled[teeth > 0] = (60, 70, 120)
tone = np.zeros_like(im); tone[:] = skin
mb = cv2.GaussianBlur(brow.astype(np.float32) / 255, (5, 5), 0)[..., None] * 0.9
res = (tone * mb + filled * (1 - mb)).astype(np.uint8)
cv2.imwrite(sys.argv[2], res, [cv2.IMWRITE_JPEG_QUALITY, 92])
print('teeth px', int((teeth > 0).sum()), 'brow px', int((brow > 0).sum()), skin)
