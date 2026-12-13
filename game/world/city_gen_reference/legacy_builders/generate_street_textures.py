import os
import math
import random
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT_DIR = r"c:\Users\mayan\OneDrive\Documents\the-last-move\scene\nexus_street\textures"
os.makedirs(OUT_DIR, exist_ok=True)


def clamp(v, lo=0, hi=255):
    return max(lo, min(hi, int(v)))


def height_to_normal(height_grid, w, h, strength=2.0):
    """Converts a 2D float height grid [0..1] into a tileable tangent-space normal map."""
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


def make_asphalt(size=512):
    rng = random.Random(101)
    albedo = Image.new("RGB", (size, size))
    rough = Image.new("L", (size, size))
    hgrid = [[0.0] * size for _ in range(size)]
    apx = albedo.load()
    rpx = rough.load()

    # Multi-frequency smooth tileable variation
    coarse = [[rng.uniform(-1.0, 1.0) for _ in range(32)] for _ in range(32)]

    for y in range(size):
        fy = (y / size) * 32.0
        iy0 = int(fy) % 32
        iy1 = (iy0 + 1) % 32
        ty = fy - int(fy)
        for x in range(size):
            fx = (x / size) * 32.0
            ix0 = int(fx) % 32
            ix1 = (ix0 + 1) % 32
            tx = fx - int(fx)
            c00 = coarse[iy0][ix0]
            c10 = coarse[iy0][ix1]
            c01 = coarse[iy1][ix0]
            c11 = coarse[iy1][ix1]
            macro = (c00 * (1 - tx) + c10 * tx) * (1 - ty) + (c01 * (1 - tx) + c11 * tx) * ty

            grit = rng.uniform(-1.0, 1.0)
            speckle = 1.0 if rng.random() < 0.035 else 0.0

            base = 38 + macro * 6 + grit * 5 + speckle * 22
            apx[x, y] = (clamp(base), clamp(base + 1), clamp(base + 3))
            hgrid[y][x] = 0.5 + macro * 0.15 + grit * 0.25 + speckle * 0.1
            rval = clamp(185 + macro * 22 - speckle * 35 + grit * 14, 110, 235)
            rpx[x, y] = rval

    normal = height_to_normal(hgrid, size, size, strength=1.8)
    albedo.save(os.path.join(OUT_DIR, "asphalt_albedo.png"))
    normal.save(os.path.join(OUT_DIR, "asphalt_normal.png"))
    rough.save(os.path.join(OUT_DIR, "asphalt_roughness.png"))


def make_paver(size=512):
    rng = random.Random(202)
    albedo = Image.new("RGB", (size, size))
    rough = Image.new("L", (size, size))
    hgrid = [[0.0] * size for _ in range(size)]
    apx = albedo.load()
    rpx = rough.load()

    cols = 4
    rows = 8
    bw = size // cols
    bh = size // rows
    seam = 4

    block_tones = [[rng.uniform(-12, 12) for _ in range(cols)] for _ in range(rows)]

    for y in range(size):
        row = y // bh
        ly = y % bh
        offset_x = (bw // 2) if (row % 2 == 1) else 0
        for x in range(size):
            sx = (x + offset_x) % size
            col = sx // bw
            lx = sx % bw

            # Distance to closest mortar seam
            dx = min(lx, bw - 1 - lx)
            dy = min(ly, bh - 1 - ly)
            d = min(dx, dy)

            grit = rng.uniform(-5, 5)
            if d < seam:
                # Mortar joint
                c = 66 + grit
                apx[x, y] = (clamp(c), clamp(c - 1), clamp(c - 4))
                hgrid[y][x] = 0.15 + (d / seam) * 0.35
                rpx[x, y] = 225
            else:
                bevel = min(1.0, (d - seam) / 5.0)
                tone = block_tones[row % rows][col % cols]
                base_r = 124 + tone + grit
                base_g = 119 + tone + grit
                base_b = 111 + tone + grit
                apx[x, y] = (clamp(base_r), clamp(base_g), clamp(base_b))
                hgrid[y][x] = 0.5 + 0.45 * bevel + grit * 0.01
                rpx[x, y] = clamp(185 - tone * 1.2 + grit * 2, 140, 225)

    normal = height_to_normal(hgrid, size, size, strength=3.2)
    albedo.save(os.path.join(OUT_DIR, "paver_albedo.png"))
    normal.save(os.path.join(OUT_DIR, "paver_normal.png"))
    rough.save(os.path.join(OUT_DIR, "paver_roughness.png"))


def make_brick(size=512):
    rng = random.Random(303)
    albedo = Image.new("RGB", (size, size))
    rough = Image.new("L", (size, size))
    hgrid = [[0.0] * size for _ in range(size)]
    apx = albedo.load()
    rpx = rough.load()

    cols = 4
    rows = 12
    bw = size // cols
    bh = size // rows
    seam = 4

    brick_palette = [
        (138, 66, 48),
        (124, 58, 42),
        (150, 74, 52),
        (114, 54, 42),
        (144, 78, 56),
    ]
    cell_color = [[rng.choice(brick_palette) for _ in range(cols)] for _ in range(rows)]

    for y in range(size):
        row = y // bh
        ly = y % bh
        offset_x = (bw // 2) if (row % 2 == 1) else 0
        for x in range(size):
            sx = (x + offset_x) % size
            col = sx // bw
            lx = sx % bw
            dx = min(lx, bw - 1 - lx)
            dy = min(ly, bh - 1 - ly)
            d = min(dx, dy)

            grit = rng.uniform(-7, 7)
            if d < seam:
                # Weathered lime mortar
                mc = 166 + grit
                apx[x, y] = (clamp(mc), clamp(mc - 4), clamp(mc - 12))
                hgrid[y][x] = 0.2 + grit * 0.01
                rpx[x, y] = 235
            else:
                bevel = min(1.0, (d - seam) / 4.0)
                br, bg, bb = cell_color[row % rows][col % cols]
                apx[x, y] = (clamp(br + grit), clamp(bg + grit * 0.7), clamp(bb + grit * 0.6))
                hgrid[y][x] = 0.55 + 0.4 * bevel + grit * 0.015
                rpx[x, y] = clamp(210 + grit * 2, 165, 242)

    normal = height_to_normal(hgrid, size, size, strength=3.4)
    albedo.save(os.path.join(OUT_DIR, "brick_albedo.png"))
    normal.save(os.path.join(OUT_DIR, "brick_normal.png"))
    rough.save(os.path.join(OUT_DIR, "brick_roughness.png"))


def make_plaster(size=512):
    """Neutral warm off-white plaster texture so albedo_color can tint cleanly."""
    rng = random.Random(404)
    albedo = Image.new("RGB", (size, size))
    rough = Image.new("L", (size, size))
    hgrid = [[0.0] * size for _ in range(size)]
    apx = albedo.load()
    rpx = rough.load()

    coarse = [[rng.uniform(-1.0, 1.0) for _ in range(16)] for _ in range(16)]

    for y in range(size):
        fy = (y / size) * 16.0
        iy0 = int(fy) % 16
        iy1 = (iy0 + 1) % 16
        ty = fy - int(fy)
        for x in range(size):
            fx = (x / size) * 16.0
            ix0 = int(fx) % 16
            ix1 = (ix0 + 1) % 16
            tx = fx - int(fx)
            macro = (coarse[iy0][ix0] * (1 - tx) + coarse[iy0][ix1] * tx) * (1 - ty) + (
                coarse[iy1][ix0] * (1 - tx) + coarse[iy1][ix1] * tx
            ) * ty
            fine = rng.uniform(-1.0, 1.0)
            v = 232 + macro * 10 + fine * 5
            apx[x, y] = (clamp(v), clamp(v - 2), clamp(v - 5))
            hgrid[y][x] = 0.5 + macro * 0.22 + fine * 0.1
            rpx[x, y] = clamp(212 + macro * 14 + fine * 8, 175, 245)

    normal = height_to_normal(hgrid, size, size, strength=1.5)
    albedo.save(os.path.join(OUT_DIR, "plaster_albedo.png"))
    normal.save(os.path.join(OUT_DIR, "plaster_normal.png"))
    rough.save(os.path.join(OUT_DIR, "plaster_roughness.png"))


def make_shutter(size=512):
    rng = random.Random(505)
    albedo = Image.new("RGB", (size, size))
    hgrid = [[0.0] * size for _ in range(size)]
    apx = albedo.load()

    slats = 16
    slat_h = size // slats
    for y in range(size):
        ly = y % slat_h
        phase = (ly / slat_h) * math.pi
        ridge = math.sin(phase)
        lock_line = 1.0 if ly < 2 else 0.0
        for x in range(size):
            streak = ((x * 13) % 7) * 0.3 + rng.uniform(-2.5, 2.5)
            base = 112 + ridge * 26 - lock_line * 42 + streak
            apx[x, y] = (clamp(base - 2), clamp(base), clamp(base + 4))
            hgrid[y][x] = 0.3 + ridge * 0.65 - lock_line * 0.25

    normal = height_to_normal(hgrid, size, size, strength=3.6)
    albedo.save(os.path.join(OUT_DIR, "shutter_albedo.png"))
    normal.save(os.path.join(OUT_DIR, "shutter_normal.png"))


def make_awning_striped(size=512):
    rng = random.Random(606)
    img = Image.new("RGB", (size, size))
    px = img.load()
    stripe_w = size // 8
    for y in range(size):
        for x in range(size):
            is_red = ((x // stripe_w) % 2) == 0
            weave = rng.uniform(-6, 6) + ((x + y) % 2) * 3
            if is_red:
                px[x, y] = (clamp(168 + weave), clamp(44 + weave * 0.5), clamp(38 + weave * 0.5))
            else:
                px[x, y] = (clamp(228 + weave), clamp(216 + weave), clamp(192 + weave))
    img.save(os.path.join(OUT_DIR, "awning_striped_albedo.png"))


def make_foliage_and_bark(size=512):
    rng = random.Random(707)
    # Bark
    bark = Image.new("RGB", (size, size))
    bgrid = [[0.0] * size for _ in range(size)]
    bpx = bark.load()
    for y in range(size):
        for x in range(size):
            groove = math.sin((x / size) * TAU_6(14) + math.sin(y * 0.04) * 1.4)
            grain = rng.uniform(-6, 6)
            v_r = 78 + groove * 16 + grain
            v_g = 62 + groove * 13 + grain * 0.8
            v_b = 48 + groove * 10 + grain * 0.7
            bpx[x, y] = (clamp(v_r), clamp(v_g), clamp(v_b))
            bgrid[y][x] = 0.5 + groove * 0.4 + grain * 0.015
    bark_norm = height_to_normal(bgrid, size, size, strength=2.6)
    bark.save(os.path.join(OUT_DIR, "bark_albedo.png"))
    bark_norm.save(os.path.join(OUT_DIR, "bark_normal.png"))

    # Foliage mottled leaves
    fol = Image.new("RGB", (size, size))
    draw = ImageDraw.Draw(fol)
    draw.rectangle([0, 0, size, size], fill=(38, 66, 30))
    for _ in range(1400):
        cx = rng.randint(0, size - 1)
        cy = rng.randint(0, size - 1)
        r = rng.randint(6, 18)
        shade = rng.randint(-16, 26)
        col = (clamp(46 + shade), clamp(82 + shade * 1.3), clamp(36 + shade * 0.8))
        for ox in (-size, 0, size):
            for oy in (-size, 0, size):
                if -r <= cx + ox <= size + r and -r <= cy + oy <= size + r:
                    draw.ellipse([cx + ox - r, cy + oy - r, cx + ox + r, cy + oy + r], fill=col)
    fol = fol.filter(ImageFilter.GaussianBlur(radius=0.8))
    fol.save(os.path.join(OUT_DIR, "foliage_albedo.png"))


def TAU_6(n):
    return math.pi * 2.0 * n


def make_signboards():
    font_bold_path = r"C:\Windows\Fonts\segoeuib.ttf"
    font_reg_path = r"C:\Windows\Fonts\segoeui.ttf"
    f_title = ImageFont.truetype(font_bold_path, 58)
    f_sub = ImageFont.truetype(font_reg_path, 29)
    f_tag = ImageFont.truetype(font_bold_path, 21)

    specs = [
        {
            "file": "sign_verma_electronics.png",
            "bg": (12, 34, 48),
            "border": (45, 210, 225),
            "title_col": (245, 250, 255),
            "sub_col": (110, 230, 240),
            "accent": (255, 165, 45),
            "title": "VERMA ELECTRONICS",
            "sub": "MOBILE  •  LAPTOPS  •  CCTV  •  REPAIRS",
            "tag": "EST. 1998",
        },
        {
            "file": "sign_apex_diagnostics.png",
            "bg": (236, 244, 242),
            "border": (16, 148, 108),
            "title_col": (14, 52, 62),
            "sub_col": (20, 128, 92),
            "accent": (16, 168, 118),
            "title": "APEX DIAGNOSTICS",
            "sub": "PATHOLOGY LAB  •  DIGITAL X-RAY  •  24x7",
            "tag": "CLINIC",
        },
        {
            "file": "sign_sharma_chai.png",
            "bg": (112, 24, 22),
            "border": (240, 192, 92),
            "title_col": (255, 244, 214),
            "sub_col": (248, 204, 118),
            "accent": (240, 192, 92),
            "title": "SHARMA CHAI & SNACKS",
            "sub": "MASALA CHAI  •  SAMOSA  •  PROVISIONS",
            "tag": "PURE",
        },
        {
            "file": "sign_nagrik_bank.png",
            "bg": (22, 26, 36),
            "border": (212, 174, 84),
            "title_col": (246, 244, 236),
            "sub_col": (218, 184, 102),
            "accent": (46, 152, 230),
            "title": "NAGRIK URBAN BANK",
            "sub": "SECTOR 7 BRANCH  •  24x7 ATM & LOCKERS",
            "tag": "ATM",
        },
    ]

    W, H = 1024, 256
    for s in specs:
        img = Image.new("RGB", (W, H), s["bg"])
        draw = ImageDraw.Draw(img)
        # Outer frame
        draw.rectangle([8, 8, W - 9, H - 9], outline=s["border"], width=6)
        draw.rectangle([20, 20, W - 21, H - 21], outline=s["accent"], width=2)

        # Left badge emblem
        draw.rectangle([38, 44, 148, H - 44], fill=s["border"])
        tb = draw.textbbox((0, 0), s["tag"], font=f_tag)
        tw, th = tb[2] - tb[0], tb[3] - tb[1]
        draw.text((93 - tw // 2, H // 2 - th // 2 - 4), s["tag"], fill=s["bg"], font=f_tag)

        # Main title
        draw.text((182, 52), s["title"], fill=s["title_col"], font=f_title)
        # Subtitle
        draw.text((184, 146), s["sub"], fill=s["sub_col"], font=f_sub)

        img.save(os.path.join(OUT_DIR, s["file"]))


if __name__ == "__main__":
    print("Generating Nexus Street PBR textures...")
    make_asphalt()
    make_paver()
    make_brick()
    make_plaster()
    make_shutter()
    make_awning_striped()
    make_foliage_and_bark()
    make_signboards()
    print("Done! Saved textures to:", OUT_DIR)
