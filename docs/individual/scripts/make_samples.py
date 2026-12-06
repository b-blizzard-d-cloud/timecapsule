#!/usr/bin/env python3
"""Генерирует учебные входные файлы для практики (всё нарисовано локально, реальных данных нет).
Запуск: python3 scripts/make_samples.py  (нужен Pillow; в CloudShell: pip install --user pillow)
Результат в samples/: card_print.jpg, card_hand.jpg, card_blank.jpg, note.pdf, card_long.png, big_noise.png
"""
import os, random, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else "samples"
os.makedirs(OUT, exist_ok=True)
random.seed(7)

def font(paths, size):
    for p in paths:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()

PRINT = ["/System/Library/Fonts/Supplemental/Georgia.ttf", "/usr/share/fonts/dejavu-serif-fonts/DejaVuSerif.ttf",
         "/usr/share/fonts/dejavu/DejaVuSerif.ttf"]
HAND = ["/System/Library/Fonts/Noteworthy.ttc", "/System/Library/Fonts/Supplemental/Bradley Hand Bold.ttf"] + PRINT

NOTE = ["Draga Ana,", "Multumesc pentru vara de la Sinaia.", "Deschide capsula in 2030, la ziua ta.",
        "Cu drag, Elena"]

def card(path, fnt, size=44, jitter=False):
    W, H = 1500, 1000
    im = Image.new("RGB", (W, H), (247, 240, 222))
    d = ImageDraw.Draw(im)
    d.rectangle([30, 30, W - 30, H - 30], outline=(120, 100, 70), width=4)
    d.line([(W // 2 + 250, 120), (W // 2 + 250, H - 120)], fill=(150, 130, 100), width=2)
    d.rectangle([W - 260, 70, W - 80, 250], outline=(150, 60, 50), width=3)   # "марка"
    f = font(fnt, size)
    y = 180
    for line in NOTE:
        x = 110 + (random.randint(-6, 6) if jitter else 0)
        d.text((x, y + (random.randint(-5, 5) if jitter else 0)), line, font=f, fill=(35, 40, 90))
        y += 120
    d.text((W // 2 + 290, 420), "Ana Exemplu", font=font(PRINT, 36), fill=(60, 60, 60))
    d.text((W // 2 + 290, 480), "str. Exemplu 1", font=font(PRINT, 36), fill=(60, 60, 60))
    if jitter:
        im = im.rotate(1.5, fillcolor=(247, 240, 222)).filter(ImageFilter.GaussianBlur(0.8))
    im.save(path, quality=92)

card(f"{OUT}/card_print.jpg", PRINT, 46)
card(f"{OUT}/card_hand.jpg", HAND, 52, jitter=True)

# фото без текста: небо, поле, солнце
W, H = 1500, 1000
im = Image.new("RGB", (W, H))
d = ImageDraw.Draw(im)
for y in range(H):
    t = y / H
    d.line([(0, y), (W, y)], fill=(int(120 + 100 * t), int(170 + 50 * t), int(235 - 60 * t)) if y < 600 else (int(70 + 30 * (t - .6)), int(130 - 40 * (t - .6)), 60))
d.ellipse([1100, 100, 1250, 250], fill=(255, 235, 150))
im.filter(ImageFilter.GaussianBlur(2)).save(f"{OUT}/card_blank.jpg", quality=90)

# настоящий PDF (минимальный), не изображение
pdf = b"%PDF-1.1\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 100]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n"
open(f"{OUT}/note.pdf", "wb").write(pdf)

# открытка с 130 словами: проверка лимита "до 100 слов"
words = ["cuvant%03d" % i for i in range(1, 131)]
im = Image.new("RGB", (1600, 1100), (247, 240, 222))
d = ImageDraw.Draw(im)
f = font(PRINT, 30)
for r in range(13):
    d.text((60, 50 + r * 78), " ".join(words[r * 10:(r + 1) * 10]), font=f, fill=(30, 30, 30))
im.save(f"{OUT}/card_long.png")

# PNG > 5 MB: шум 2400x1800 RGB без сжатия выигрыша
noise = Image.frombytes("RGB", (2000, 1500), random.Random(7).randbytes(2000 * 1500 * 3))
noise.save(f"{OUT}/big_noise.png")
for n in sorted(os.listdir(OUT)):
    print(f"{n}\t{os.path.getsize(os.path.join(OUT, n))} bytes")
