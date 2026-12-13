import os
import random
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT_DIR = r"c:\Users\mayan\OneDrive\Documents\the-last-move\scene\nexus_street\textures"
os.makedirs(OUT_DIR, exist_ok=True)


def clamp(v, lo=0, hi=255):
    return max(lo, min(hi, int(v)))


def make_grass(size=512):
    rng = random.Random(808)
    img = Image.new("RGB", (size, size))
    px = img.load()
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
            blade = rng.uniform(-10, 10)
            px[x, y] = (
                clamp(44 + macro * 12 + blade * 0.6),
                clamp(84 + macro * 18 + blade),
                clamp(36 + macro * 8 + blade * 0.5),
            )
    img = img.filter(ImageFilter.GaussianBlur(radius=0.5))
    img.save(os.path.join(OUT_DIR, "grass_albedo.png"))


def make_striped_awning(filename, col_a, col_b, seed_val, size=512):
    rng = random.Random(seed_val)
    img = Image.new("RGB", (size, size))
    px = img.load()
    stripe_w = size // 8
    for y in range(size):
        for x in range(size):
            use_a = ((x // stripe_w) % 2) == 0
            weave = rng.uniform(-6, 6) + ((x + y) % 2) * 3
            base = col_a if use_a else col_b
            px[x, y] = (clamp(base[0] + weave), clamp(base[1] + weave * 0.8), clamp(base[2] + weave * 0.8))
    img.save(os.path.join(OUT_DIR, filename))


def make_district_signboards():
    font_bold_path = r"C:\Windows\Fonts\segoeuib.ttf"
    font_reg_path = r"C:\Windows\Fonts\segoeui.ttf"
    f_title = ImageFont.truetype(font_bold_path, 54)
    f_sub = ImageFont.truetype(font_reg_path, 28)
    f_tag = ImageFont.truetype(font_bold_path, 20)

    specs = [
        {
            "file": "sign_spice_cafe.png",
            "bg": (38, 22, 16),
            "border": (235, 148, 42),
            "title_col": (255, 244, 224),
            "sub_col": (245, 185, 92),
            "accent": (212, 82, 42),
            "title": "BOMBAY SPICE CAFE",
            "sub": "SOUTH INDIAN  •  SNACKS  •  FILTER COFFEE",
            "tag": "CAFE",
        },
        {
            "file": "sign_shanti_medical.png",
            "bg": (242, 248, 245),
            "border": (24, 152, 78),
            "title_col": (16, 64, 42),
            "sub_col": (26, 136, 72),
            "accent": (220, 48, 48),
            "title": "SHANTI MEDICALS",
            "sub": "CHEMIST  •  DRUGGIST  •  24x7 PHARMACY",
            "tag": "24x7",
        },
        {
            "file": "sign_metro_hardware.png",
            "bg": (28, 38, 56),
            "border": (242, 198, 48),
            "title_col": (250, 250, 252),
            "sub_col": (242, 208, 86),
            "accent": (226, 112, 34),
            "title": "METRO HARDWARE",
            "sub": "PAINTS  •  SANITARYWARE  •  ELECTRICALS",
            "tag": "TOOLS",
        },
        {
            "file": "sign_bazaar_textiles.png",
            "bg": (92, 16, 48),
            "border": (242, 196, 86),
            "title_col": (255, 244, 218),
            "sub_col": (248, 206, 128),
            "accent": (222, 88, 122),
            "title": "KALA MANDIR SILKS",
            "sub": "HANDLOOM  •  SAREES  •  ETHNIC WEAR",
            "tag": "SILK",
        },
        {
            "file": "sign_nexus_fincorp.png",
            "bg": (16, 22, 32),
            "border": (92, 178, 226),
            "title_col": (244, 248, 255),
            "sub_col": (146, 204, 238),
            "accent": (92, 178, 226),
            "title": "NEXUS FINCORP",
            "sub": "TOWER A  •  CORPORATE HEADQUARTERS",
            "tag": "HQ",
        },
        {
            "file": "sign_indra_infotech.png",
            "bg": (18, 34, 38),
            "border": (48, 212, 178),
            "title_col": (242, 252, 250),
            "sub_col": (118, 226, 202),
            "accent": (48, 212, 178),
            "title": "INDRA INFOTECH",
            "sub": "DATA SYSTEMS  •  CLOUD INFRASTRUCTURE",
            "tag": "TECH",
        },
        {
            "file": "sign_civic_hall.png",
            "bg": (46, 38, 30),
            "border": (224, 188, 108),
            "title_col": (250, 244, 228),
            "sub_col": (226, 198, 134),
            "accent": (212, 136, 46),
            "title": "NEXUS CIVIC CENTRE",
            "sub": "MUNICIPAL CORPORATION  •  PUBLIC ARCHIVES",
            "tag": "CIVIC",
        },
        {
            "file": "sign_bus_stop.png",
            "bg": (16, 62, 118),
            "border": (246, 212, 58),
            "title_col": (255, 255, 255),
            "sub_col": (246, 222, 110),
            "accent": (246, 212, 58),
            "title": "SECTOR 7 BUS TERMINAL",
            "sub": "CITY TRANSIT  •  ROUTES 104  •  217  •  402",
            "tag": "BUS",
        },
    ]

    W, H = 1024, 256
    for s in specs:
        img = Image.new("RGB", (W, H), s["bg"])
        draw = ImageDraw.Draw(img)
        draw.rectangle([8, 8, W - 9, H - 9], outline=s["border"], width=6)
        draw.rectangle([20, 20, W - 21, H - 21], outline=s["accent"], width=2)

        draw.rectangle([38, 44, 148, H - 44], fill=s["border"])
        tb = draw.textbbox((0, 0), s["tag"], font=f_tag)
        tw, th = tb[2] - tb[0], tb[3] - tb[1]
        draw.text((93 - tw // 2, H // 2 - th // 2 - 4), s["tag"], fill=s["bg"], font=f_tag)

        draw.text((178, 54), s["title"], fill=s["title_col"], font=f_title)
        draw.text((180, 146), s["sub"], fill=s["sub_col"], font=f_sub)
        img.save(os.path.join(OUT_DIR, s["file"]))


if __name__ == "__main__":
    print("Generating District Textures & Signboards...")
    make_grass()
    make_striped_awning("awning_blue_albedo.png", (32, 74, 134), (226, 224, 212), 611)
    make_striped_awning("awning_green_albedo.png", (34, 102, 62), (228, 222, 204), 612)
    make_district_signboards()
    print("Done!")
