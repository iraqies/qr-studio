"""
fix_qr.py - remove seam / crease lines crossing a QR code in a photo.

The QR is printed across wall tiles, so the tile gaps cut through the modules
and stop it from scanning. This script:

  1. locates the QR code,
  2. finds long, near-horizontal / near-vertical lines inside it (the seams),
  3. inpaints those lines away,
  4. optionally binarizes the QR for a crisp result,
  5. tries to decode the result as a sanity check.

Usage:
  python fix_qr.py photo.jpg                  # writes photo_fixed.png
  python fix_qr.py photo.jpg -o clean.png --binarize
  python fix_qr.py photo.jpg --crop 335 843 922 703   # manual QR box x y w h
"""

import argparse
import sys

import cv2
import numpy as np


# ---------------------------------------------------------------- QR location
def _valid_bbox(box, shape):
    x, y, w, h = box
    H, W = shape
    return (
        w > 50 and h > 50
        and x > 5 and y > 5
        and x + w < W - 5 and y + h < H - 5
        and 0.4 < w / h < 2.5
        and w < 0.85 * W and h < 0.85 * H
    )


def find_qr_bbox(gray):
    """Locate the QR code. Returns (x, y, w, h) or None."""
    H, W = gray.shape

    # 1) OpenCV detector - but only trust a sane bounding box
    try:
        ok, pts = cv2.QRCodeDetector().detect(gray)
        if ok and pts is not None:
            pts = np.asarray(pts).reshape(-1, 2)
            x, y = pts.min(axis=0).astype(int)
            x2, y2 = pts.max(axis=0).astype(int)
            box = (x, y, x2 - x, y2 - y)
            if _valid_bbox(box, gray.shape):
                return box
    except cv2.error:
        pass

    # 2) fallback: densest square-ish dark cluster near the image center
    dark = (gray < 150).astype(np.float32)
    cell = 32
    gh, gw = H // cell, W // cell
    if gh < 4 or gw < 4:
        return None
    dens = dark[: gh * cell, : gw * cell].reshape(gh, cell, gw, cell).mean(axis=(1, 3))
    grid = (dens > 0.25).astype(np.uint8)
    n, lab, stats, _ = cv2.connectedComponentsWithStats(grid, 8)
    best, best_d = None, 1e18
    cy, cx = gh / 2, gw / 2
    for i in range(1, n):
        gx, gy, gwd, ght, area = stats[i]
        if area < 30 or not (0.45 < gwd / ght < 2.2):
            continue
        d = (gx + gwd / 2 - cx) ** 2 + (gy + ght / 2 - cy) ** 2
        if d < best_d:
            best_d, best = d, (gx * cell, gy * cell, gwd * cell, ght * cell)
    return best


# ---------------------------------------------------------------- seam removal
def find_seam_lines(gray, bbox, angle_tol=10.0, min_len_frac=0.6):
    """Find long near-axis lines (tile seams) inside the QR area."""
    x, y, w, h = bbox
    # small margin so seams that run just outside the modules are included
    mx, my = int(0.03 * w), int(0.03 * h)
    x0, y0 = max(0, x - mx), max(0, y - my)
    x1, y1 = min(gray.shape[1], x + w + mx), min(gray.shape[0], y + h + my)
    roi = gray[y0:y1, x0:x1]
    rh, rw = roi.shape

    mask = (roi < 160).astype(np.uint8) * 255
    mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, np.ones((2, 2), np.uint8))

    segs = cv2.HoughLinesP(
        mask, 1, np.pi / 720,
        threshold=int(0.35 * max(rw, rh)),
        minLineLength=int(min_len_frac * max(rw, rh)),
        maxLineGap=20,
    )
    if segs is None:
        return []

    # keep near-horizontal / near-vertical segments, merge them into lines
    lines = []  # each: [angle, offset_at_ref, min_extent, max_extent]
    ref = 0
    for xa, ya, xb, yb in segs[:, 0]:
        length = np.hypot(xb - xa, yb - ya)
        ang = np.degrees(np.arctan2(yb - ya, xb - xa))
        horizontal = abs(ang) <= angle_tol or abs(ang) >= 180 - angle_tol
        vertical = abs(abs(ang) - 90) <= angle_tol
        if not (horizontal or vertical):
            continue
        if horizontal:
            a = np.degrees(np.arctan2(yb - ya, xb - xa))
            off = ((ya + yb) / 2) - np.tan(np.radians(a)) * ((xa + xb) / 2 - ref)
            lo, hi = min(xa, xb), max(xa, xb)
        else:
            a = np.degrees(np.arctan2(yb - ya, xb - xa)) - 90
            off = ((xa + xb) / 2) - np.tan(np.radians(a)) * ((ya + yb) / 2 - ref)
            lo, hi = min(ya, yb), max(ya, yb)
        merged = False
        for ln in lines:
            if abs(ln[0] - a) < 3 and abs(ln[1] - off) < 12:
                ln[1] = 0.5 * (ln[1] + off)
                ln[2] = min(ln[2], lo)
                ln[3] = max(ln[3], hi)
                merged = True
                break
        if not merged:
            lines.append([a, off, lo, hi, horizontal])

    out = []
    for a, off, lo, hi, horiz in lines:
        if hi - lo < min_len_frac * (rw if horiz else rh) * 0.8:
            continue
        out.append((a, off, lo, hi, horiz))
    # convert to absolute coordinates
    abs_lines = []
    for a, off, lo, hi, horiz in out:
        t = np.tan(np.radians(a))
        if horiz:
            p1 = (int(x0 + lo), int(y0 + off + t * (lo - ref)))
            p2 = (int(x0 + hi), int(y0 + off + t * (hi - ref)))
        else:
            p1 = (int(x0 + off + t * (lo - ref)), int(y0 + lo))
            p2 = (int(x0 + off + t * (hi - ref)), int(y0 + hi))
        abs_lines.append((a, p1, p2, horiz))
    return abs_lines


def remove_seams(img, lines, thickness=11):
    mask = np.zeros(img.shape[:2], np.uint8)
    H, W = img.shape[:2]
    for a, p1, p2, horiz in lines:
        # extend the line across the whole image along its direction
        t = np.tan(np.radians(a))
        if horiz:
            xs = [0, W - 1]
            q1 = (xs[0], int(p1[1] + t * (xs[0] - p1[0])))
            q2 = (xs[1], int(p1[1] + t * (xs[1] - p1[0])))
        else:
            ys = [0, H - 1]
            q1 = (int(p1[0] + t * (ys[0] - p1[1])), ys[0])
            q2 = (int(p1[0] + t * (ys[1] - p1[1])), ys[1])
        cv2.line(mask, q1, q2, 255, thickness)
    if mask.max() == 0:
        return img
    return cv2.inpaint(img, mask, 6, cv2.INPAINT_TELEA)


def binarize_qr(img, bbox):
    x, y, w, h = bbox
    roi = cv2.cvtColor(img[y:y + h, x:x + w], cv2.COLOR_BGR2GRAY)
    roi = cv2.GaussianBlur(roi, (3, 3), 0)
    bw = cv2.adaptiveThreshold(roi, 255, cv2.ADAPTIVE_THRESH_MEAN_C,
                              cv2.THRESH_BINARY, 35, 10)
    out = img.copy()
    out[y:y + h, x:x + w] = cv2.cvtColor(bw, cv2.COLOR_GRAY2BGR)
    return out


def try_decode(img):
    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    for det in (cv2.QRCodeDetector(), cv2.QRCodeDetectorAruco()):
        try:
            data, _, _ = det.detectAndDecode(gray)
            if data:
                return data
        except cv2.error:
            pass
    return None


# ----------------------------------------------------------------------- main
def main():
    ap = argparse.ArgumentParser(description="Remove seam lines crossing a QR code photo.")
    ap.add_argument("input")
    ap.add_argument("-o", "--output", default=None, help="output path (default <input>_fixed.png)")
    ap.add_argument("--crop", type=int, nargs=4, metavar=("X", "Y", "W", "H"),
                    help="manual QR region if auto-detection fails")
    ap.add_argument("--thickness", type=int, default=11, help="seam mask width in px (default 11)")
    ap.add_argument("--binarize", action="store_true", help="output a crisp black/white QR")
    ap.add_argument("--show", action="store_true", help="show before/after windows")
    args = ap.parse_args()

    img = cv2.imread(args.input)
    if img is None:
        sys.exit(f"could not read image: {args.input}")
    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)

    bbox = tuple(args.crop) if args.crop else find_qr_bbox(gray)
    if bbox is None:
        h, w = gray.shape
        bbox = (w // 4, h // 4, w // 2, h // 2)
        print("QR not found, using center crop. Pass --crop x y w h if wrong.")
    print(f"QR region: x={bbox[0]} y={bbox[1]} w={bbox[2]} h={bbox[3]}")

    seams = find_seam_lines(gray, bbox)
    print(f"seam lines found: {len(seams)}")
    for a, p1, p2, horiz in seams:
        kind = "horizontal" if horiz else "vertical"
        print(f"  {kind} {a:+.1f}deg  {p1} -> {p2}")

    fixed = remove_seams(img, seams, thickness=args.thickness)
    if args.binarize:
        fixed = binarize_qr(fixed, bbox)

    before = try_decode(img)
    after = try_decode(fixed)
    print(f"decode before: {before if before else 'FAILED'}")
    print(f"decode after : {after if after else 'FAILED'}")

    out = args.output or (args.input.rsplit(".", 1)[0] + "_fixed.png")
    cv2.imwrite(out, fixed)
    print(f"saved: {out}")

    if args.show:
        cv2.imshow("before", img)
        cv2.imshow("after", fixed)
        cv2.waitKey(0)
        cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
