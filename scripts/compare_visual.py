#!/usr/bin/env python3
"""Visual parity regression tool comparing macOS Metal frames against Windows Golden Reference PNGs.

Metrics:
  - Windowed SSIM (Gaussian sigma=1.5, 11x11 separable approximation via box/gaussian weights)
  - Approximate CIE76 Delta-E (sRGB -> XYZ -> Lab, D65)
  - Mean / P95 absolute RGB difference (0..255)
Outputs side-by-side comparison + diff heatmap PNG when --diff-out is supplied.
"""

from __future__ import annotations

import argparse
import json
import pathlib
import sys

import numpy as np
from PIL import Image


def load_rgb(path: pathlib.Path, size: tuple[int, int] | None = None) -> np.ndarray:
    img = Image.open(path).convert("RGB")
    if size is not None and img.size != size:
        img = img.resize(size, Image.Resampling.BICUBIC)
    return np.asarray(img, dtype=np.float32)


def srgb_to_lab(rgb_u8_float: np.ndarray) -> np.ndarray:
    c = np.clip(rgb_u8_float / 255.0, 0.0, 1.0)
    lin = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    # sRGB D65 -> XYZ
    r, g, b = lin[..., 0], lin[..., 1], lin[..., 2]
    x = r * 0.4124564 + g * 0.3575761 + b * 0.1804375
    y = r * 0.2126729 + g * 0.7151522 + b * 0.0721750
    z = r * 0.0193339 + g * 0.1191920 + b * 0.9503041
    # Normalize by D65 white point
    x /= 0.95047
    z /= 1.08883
    delta = 6.0 / 29.0
    t = np.stack([x, y, z], axis=-1)
    f = np.where(t > delta**3, np.cbrt(t), t / (3.0 * delta**2) + 4.0 / 29.0)
    l_ch = 116.0 * f[..., 1] - 16.0
    a_ch = 500.0 * (f[..., 0] - f[..., 1])
    b_ch = 200.0 * (f[..., 1] - f[..., 2])
    return np.stack([l_ch, a_ch, b_ch], axis=-1)


def gaussian_kernel_1d(size: int = 11, sigma: float = 1.5) -> np.ndarray:
    coords = np.arange(size, dtype=np.float32) - (size - 1) / 2.0
    k = np.exp(-(coords**2) / (2.0 * sigma**2))
    return k / k.sum()


def convolve_separable_2d(img: np.ndarray, k: np.ndarray) -> np.ndarray:
    pad = len(k) // 2
    padded = np.pad(img, ((0, 0), (pad, pad)), mode="reflect")
    horiz = sum(k[i] * padded[:, i : i + img.shape[1]] for i in range(len(k)))
    padded_v = np.pad(horiz, ((pad, pad), (0, 0)), mode="reflect")
    vert = sum(k[i] * padded_v[i : i + img.shape[0], :] for i in range(len(k)))
    return vert


def compute_ssim_map(a_rgb: np.ndarray, b_rgb: np.ndarray) -> np.ndarray:
    # Luminance (Rec.709) SSIM map (0..1)
    la = 0.2126 * a_rgb[..., 0] + 0.7152 * a_rgb[..., 1] + 0.0722 * a_rgb[..., 2]
    lb = 0.2126 * b_rgb[..., 0] + 0.7152 * b_rgb[..., 1] + 0.0722 * b_rgb[..., 2]
    k = gaussian_kernel_1d(11, 1.5)
    mu_a = convolve_separable_2d(la, k)
    mu_b = convolve_separable_2d(lb, k)
    mu_a2 = mu_a * mu_a
    mu_b2 = mu_b * mu_b
    mu_ab = mu_a * mu_b
    sig_a2 = np.maximum(0.0, convolve_separable_2d(la * la, k) - mu_a2)
    sig_b2 = np.maximum(0.0, convolve_separable_2d(lb * lb, k) - mu_b2)
    sig_ab = convolve_separable_2d(la * lb, k) - mu_ab
    c1 = (0.01 * 255.0) ** 2
    c2 = (0.03 * 255.0) ** 2
    num = (2.0 * mu_ab + c1) * (2.0 * sig_ab + c2)
    den = (mu_a2 + mu_b2 + c1) * (sig_a2 + sig_b2 + c2)
    return np.clip(num / np.maximum(den, 1e-6), -1.0, 1.0)


def make_heatmap(delta_e: np.ndarray) -> np.ndarray:
    # Map Delta-E 0..40 -> blue/green/yellow/red heat gradient
    v = np.clip(delta_e / 40.0, 0.0, 1.0)
    r = np.clip(2.0 * v, 0.0, 1.0)
    g = np.clip(np.where(v < 0.5, 2.0 * v, 2.0 - 2.0 * v), 0.0, 1.0)
    b = np.clip(1.0 - 2.0 * v, 0.0, 1.0)
    return (np.stack([r, g, b], axis=-1) * 255.0).astype(np.uint8)


def compare_pair(
    ref_path: pathlib.Path,
    cand_path: pathlib.Path,
    mask_path: pathlib.Path | None = None,
    diff_out: pathlib.Path | None = None,
) -> dict:
    ref_img = Image.open(ref_path).convert("RGB")
    ref = np.asarray(ref_img, dtype=np.float32)
    cand = load_rgb(cand_path, size=ref_img.size)

    ssim_map = compute_ssim_map(ref, cand)
    lab_ref = srgb_to_lab(ref)
    lab_cand = srgb_to_lab(cand)
    delta_e = np.linalg.norm(lab_ref - lab_cand, axis=-1)
    rgb_abs = np.abs(ref - cand).mean(axis=-1)

    if mask_path is not None:
        mask_img = Image.open(mask_path).convert("L")
        if mask_img.size != ref_img.size:
            mask_img = mask_img.resize(ref_img.size, Image.Resampling.NEAREST)
        mask = np.asarray(mask_img) >= 128
        if not np.any(mask):
            raise ValueError(f"Mask {mask_path} selects zero pixels")
    else:
        mask = np.ones(ref.shape[:2], dtype=bool)

    result = {
        "reference": str(ref_path),
        "candidate": str(cand_path),
        "size": f"{ref_img.width}x{ref_img.height}",
        "masked_pixels": int(mask.sum()),
        "ssim": round(float(ssim_map[mask].mean()), 6),
        "mean_delta_e": round(float(delta_e[mask].mean()), 4),
        "p95_delta_e": round(float(np.percentile(delta_e[mask], 95)), 4),
        "mean_rgb_mae": round(float(rgb_abs[mask].mean()), 4),
        "p95_rgb_mae": round(float(np.percentile(rgb_abs[mask], 95)), 4),
    }

    if diff_out is not None:
        diff_out.parent.mkdir(parents=True, exist_ok=True)
        heat = make_heatmap(delta_e)
        strip = np.concatenate([ref.astype(np.uint8), cand.astype(np.uint8), heat], axis=1)
        Image.fromarray(strip).save(diff_out)
        result["diff_image"] = str(diff_out)

    return result


def main() -> None:
    parser = argparse.ArgumentParser(description="Compare candidate PNG(s) against Windows Golden Reference PNG(s).")
    parser.add_argument("--ref", required=True, help="Reference PNG or directory")
    parser.add_argument("--cand", required=True, help="Candidate PNG or directory")
    parser.add_argument("--mask", help="Optional grayscale mask PNG (white = included)")
    parser.add_argument("--diff-out", help="Output PNG (single) or directory (batch) for side-by-side heatmap")
    parser.add_argument("--min-ssim", type=float, default=0.0, help="Fail if SSIM < threshold")
    parser.add_argument("--max-delta-e", type=float, default=999.0, help="Fail if mean Delta-E > threshold")
    parser.add_argument("--json-out", help="Optional JSON report path")
    args = parser.parse_args()

    ref_p = pathlib.Path(args.ref)
    cand_p = pathlib.Path(args.cand)
    mask_p = pathlib.Path(args.mask) if args.mask else None
    diff_p = pathlib.Path(args.diff_out) if args.diff_out else None

    if ref_p.is_file() and cand_p.is_file():
        res = compare_pair(ref_p, cand_p, mask_p, diff_p)
        ok = res["ssim"] >= args.min_ssim and res["mean_delta_e"] <= args.max_delta_e
        res["passed"] = ok
        payload = json.dumps(res, ensure_ascii=False, indent=2)
        if args.json_out:
            pathlib.Path(args.json_out).write_text(payload + "\n", encoding="utf-8")
        print(payload)
        if not ok:
            sys.exit(1)
        return

    if ref_p.is_dir() and cand_p.is_dir():
        rows = []
        all_ok = True
        for ref_file in sorted(ref_p.glob("*.png")):
            cand_file = cand_p / ref_file.name
            if not cand_file.is_file():
                rows.append({"reference": str(ref_file), "candidate": str(cand_file), "passed": False, "error": "missing"})
                all_ok = False
                continue
            out_file = (diff_p / ref_file.name) if diff_p else None
            res = compare_pair(ref_file, cand_file, mask_p, out_file)
            res["passed"] = res["ssim"] >= args.min_ssim and res["mean_delta_e"] <= args.max_delta_e
            all_ok = all_ok and res["passed"]
            rows.append(res)
        report = {"passed": all_ok, "count": len(rows), "results": rows}
        payload = json.dumps(report, ensure_ascii=False, indent=2)
        if args.json_out:
            pathlib.Path(args.json_out).write_text(payload + "\n", encoding="utf-8")
        print(payload)
        if not all_ok:
            sys.exit(1)
        return

    print("ERROR: --ref and --cand must both be files or both be directories", file=sys.stderr)
    sys.exit(2)


if __name__ == "__main__":
    main()
