import math
import os
import random
from PIL import Image, ImageFilter

OUT_DIR = os.path.normpath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
)
os.makedirs(OUT_DIR, exist_ok=True)


def clamp(v: float, lo: int = 0, hi: int = 255) -> int:
    return max(lo, min(hi, int(v)))


def height_to_normal(height_grid, w: int, h: int, strength: float = 2.0) -> Image.Image:
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        ym = (y - 1) % h
        yp = (y + 1) % h
        row_m = height_grid[ym]
        row_p = height_grid[yp]
        row_c = height_grid[y]
        for x in range(w):
            xm = (x - 1) % w
            xp = (x + 1) % w
            dx = (row_c[xp] - row_c[xm]) * strength
            dy = (row_p[x] - row_m[x]) * strength
            nx = -dx
            ny = -dy
            nz = 1.0
            inv_len = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
            px[x, y] = (
                clamp((nx * inv_len * 0.5 + 0.5) * 255.0),
                clamp((ny * inv_len * 0.5 + 0.5) * 255.0),
                clamp((nz * inv_len * 0.5 + 0.5) * 255.0),
            )
    return img


def make_avenue_asphalt(size: int = 512) -> None:
    """Realistic dark Indian metro asphalt with aggregate grain and subtle tire-wear bands."""
    rng = random.Random(1101)
    albedo = Image.new("RGB", (size, size))
    rough = Image.new("L", (size, size))
    hgrid = [[0.0] * size for _ in range(size)]
    apx = albedo.load()
    rpx = rough.load()

    coarse = [[rng.uniform(-1.0, 1.0) for _ in range(24)] for _ in range(24)]
    for y in range(size):
        fy = (y / size) * 24.0
        iy0 = int(fy) % 24
        iy1 = (iy0 + 1) % 24
        ty = fy - int(fy)
        for x in range(size):
            fx = (x / size) * 24.0
            ix0 = int(fx) % 24
            ix1 = (ix0 + 1) % 24
            tx = fx - int(fx)
            macro = (coarse[iy0][ix0] * (1 - tx) + coarse[iy0][ix1] * tx) * (1 - ty) + (
                coarse[iy1][ix0] * (1 - tx) + coarse[iy1][ix1] * tx
            ) * ty

            # Subtle longitudinal road wear along U
            tire_band = math.sin((x / size) * math.tau * 2.0) * 0.5 + 0.5
            grit = rng.uniform(-1.0, 1.0)
            speck = 1.0 if rng.random() < 0.045 else 0.0
            tar_patch = -4.0 if (macro > 0.42) else 0.0

            base = 34.0 + macro * 5.5 + grit * 4.5 + speck * 18.0 + tire_band * 3.5 + tar_patch
            apx[x, y] = (clamp(base), clamp(base + 1), clamp(base + 3))
            hgrid[y][x] = 0.5 + macro * 0.14 + grit * 0.22 + speck * 0.08
            rval = clamp(192 + macro * 18 - tire_band * 16 - speck * 28 + grit * 10, 120, 238)
            rpx[x, y] = rval

    normal = height_to_normal(hgrid, size, size, strength=1.9)
    albedo.save(os.path.join(OUT_DIR, "asphalt_avenue_albedo.png"))
    normal.save(os.path.join(OUT_DIR, "asphalt_avenue_normal.png"))
    rough.save(os.path.join(OUT_DIR, "asphalt_avenue_roughness.png"))


def make_granite_sidewalk(size: int = 512) -> None:
    """Clean Indian metropolitan granite slab & interlocking footpath tile texture."""
    rng = random.Random(2202)
    albedo = Image.new("RGB", (size, size))
    rough = Image.new("L", (size, size))
    hgrid = [[0.0] * size for _ in range(size)]
    apx = albedo.load()
    rpx = rough.load()

    cols, rows = 4, 4
    bw, bh = size // cols, size // rows
    seam = 3
    tile_tone = [[rng.uniform(-9.0, 9.0) for _ in range(cols)] for _ in range(rows)]

    for y in range(size):
        r = y // bh
        ly = y % bh
        for x in range(size):
            c = x // bw
            lx = x % bw
            d = min(lx, bw - 1 - lx, ly, bh - 1 - ly)
            grit = rng.uniform(-4.5, 4.5)
            fleck = 6.0 if rng.random() < 0.06 else (-5.0 if rng.random() < 0.05 else 0.0)
            if d < seam:
                v = 72 + grit
                apx[x, y] = (clamp(v), clamp(v - 1), clamp(v - 3))
                hgrid[y][x] = 0.2 + (d / seam) * 0.35
                rpx[x, y] = 228
            else:
                bevel = min(1.0, (d - seam) / 4.0)
                t = tile_tone[r][c]
                br = 134 + t + grit + fleck
                bg = 130 + t + grit + fleck
                bb = 125 + t + grit + fleck
                apx[x, y] = (clamp(br), clamp(bg), clamp(bb))
                hgrid[y][x] = 0.55 + 0.38 * bevel + grit * 0.01
                rpx[x, y] = clamp(178 - t * 1.1 + grit * 2.0, 135, 220)

    normal = height_to_normal(hgrid, size, size, strength=2.6)
    albedo.save(os.path.join(OUT_DIR, "sidewalk_granite_albedo.png"))
    normal.save(os.path.join(OUT_DIR, "sidewalk_granite_normal.png"))
    rough.save(os.path.join(OUT_DIR, "sidewalk_granite_roughness.png"))


def make_curtain_wall(size: int = 512) -> None:
    """Modern glass curtain-wall facade with aluminum mullions and recessed spandrel bands."""
    rng = random.Random(3303)
    albedo = Image.new("RGB", (size, size))
    rough = Image.new("L", (size, size))
    hgrid = [[0.0] * size for _ in range(size)]
    apx = albedo.load()
    rpx = rough.load()

    cols = 4
    rows = 2
    cw = size // cols
    rh = size // rows

    pane_tint = [[rng.uniform(-6.0, 8.0) for _ in range(cols)] for _ in range(rows)]

    for y in range(size):
        r = y // rh
        ly = y % rh
        in_spandrel = ly < int(rh * 0.24)
        for x in range(size):
            c = x // cw
            lx = x % cw
            is_mullion = lx < 5 or lx >= cw - 5 or ly < 5 or ly >= rh - 5
            is_transom = abs(ly - int(rh * 0.24)) < 4

            if is_mullion or is_transom:
                noise = rng.uniform(-3.0, 3.0)
                apx[x, y] = (clamp(58 + noise), clamp(63 + noise), clamp(70 + noise))
                hgrid[y][x] = 0.92
                rpx[x, y] = 105
            elif in_spandrel:
                noise = rng.uniform(-2.0, 2.0)
                apx[x, y] = (clamp(26 + noise), clamp(34 + noise), clamp(44 + noise))
                hgrid[y][x] = 0.45
                rpx[x, y] = 78
            else:
                # Subtle sky-gradient reflection inside office glass pane
                grad = 1.0 - (ly - rh * 0.24) / max(1.0, rh * 0.76)
                t = pane_tint[r][c]
                gr = 24 + grad * 18 + t * 0.6
                gg = 44 + grad * 26 + t * 0.8
                gb = 64 + grad * 34 + t
                apx[x, y] = (clamp(gr), clamp(gg), clamp(gb))
                hgrid[y][x] = 0.22
                rpx[x, y] = 28

    normal = height_to_normal(hgrid, size, size, strength=2.8)
    albedo.save(os.path.join(OUT_DIR, "curtain_wall_albedo.png"))
    normal.save(os.path.join(OUT_DIR, "curtain_wall_normal.png"))
    rough.save(os.path.join(OUT_DIR, "curtain_wall_roughness.png"))


def make_acp_panel(size: int = 512) -> None:
    """Neutral architectural Aluminium Composite Panel (ACP) cladding grid."""
    rng = random.Random(4404)
    albedo = Image.new("RGB", (size, size))
    rough = Image.new("L", (size, size))
    hgrid = [[0.0] * size for _ in range(size)]
    apx = albedo.load()
    rpx = rough.load()

    cols, rows = 4, 8
    bw, bh = size // cols, size // rows
    seam = 3
    panel_tone = [[rng.uniform(-7.0, 7.0) for _ in range(cols)] for _ in range(rows)]

    for y in range(size):
        r = y // bh
        ly = y % bh
        for x in range(size):
            c = x // bw
            lx = x % bw
            d = min(lx, bw - 1 - lx, ly, bh - 1 - ly)
            noise = rng.uniform(-2.0, 2.0)
            if d < seam:
                apx[x, y] = (clamp(96 + noise), clamp(98 + noise), clamp(102 + noise))
                hgrid[y][x] = 0.20
                rpx[x, y] = 170
            else:
                t = panel_tone[r][c]
                v = 218 + t + noise
                apx[x, y] = (clamp(v), clamp(v), clamp(v + 2))
                hgrid[y][x] = 0.82
                rpx[x, y] = clamp(118 - t, 85, 155)

    normal = height_to_normal(hgrid, size, size, strength=2.4)
    albedo.save(os.path.join(OUT_DIR, "acp_panel_albedo.png"))
    normal.save(os.path.join(OUT_DIR, "acp_panel_normal.png"))
    rough.save(os.path.join(OUT_DIR, "acp_panel_roughness.png"))


def make_jaali_screen(size: int = 512) -> None:
    """Modern Indian architectural perforated/louvered sun-screen panel texture."""
    rng = random.Random(5505)
    albedo = Image.new("RGB", (size, size))
    rough = Image.new("L", (size, size))
    hgrid = [[0.0] * size for _ in range(size)]
    apx = albedo.load()
    rpx = rough.load()

    cols, rows = 8, 8
    cw, rh = size // cols, size // rows
    for y in range(size):
        ly = y % rh
        for x in range(size):
            lx = x % cw
            in_slit = (cw * 0.24 <= lx <= cw * 0.76) and (rh * 0.20 <= ly <= rh * 0.80)
            noise = rng.uniform(-4.0, 4.0)
            if in_slit:
                apx[x, y] = (clamp(46 + noise), clamp(44 + noise), clamp(42 + noise))
                hgrid[y][x] = 0.15
                rpx[x, y] = 225
            else:
                apx[x, y] = (clamp(198 + noise), clamp(182 + noise), clamp(156 + noise))
                hgrid[y][x] = 0.88
                rpx[x, y] = 185

    normal = height_to_normal(hgrid, size, size, strength=3.0)
    albedo.save(os.path.join(OUT_DIR, "jaali_screen_albedo.png"))
    normal.save(os.path.join(OUT_DIR, "jaali_screen_normal.png"))
    rough.save(os.path.join(OUT_DIR, "jaali_screen_roughness.png"))


if __name__ == "__main__":
    print("Generating Nayagarh Downtown PBR textures...")
    make_avenue_asphalt()
    make_granite_sidewalk()
    make_curtain_wall()
    make_acp_panel()
    make_jaali_screen()
    print("Done! Saved to", OUT_DIR)
