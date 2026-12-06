#!/usr/bin/env python3
"""Схема устройства решения: report/scheme.png (светлая бумага, тёмно-зелёный акцент)."""
from PIL import Image, ImageDraw, ImageFont
W, H = 2000, 1000
BG, INK, GREEN, GREY, RED = (250, 246, 233), (31, 42, 36), (29, 90, 53), (150, 145, 120), (138, 43, 31)
G = "/System/Library/Fonts/Supplemental/Georgia.ttf"; GB = "/System/Library/Fonts/Supplemental/Georgia Bold.ttf"
GI = "/System/Library/Fonts/Supplemental/Georgia Italic.ttf"; M = "/System/Library/Fonts/Menlo.ttc"
f = lambda p, s: ImageFont.truetype(p, s)
im = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(im)
d.rectangle([20, 20, W - 20, H - 20], outline=INK, width=2)
d.text((60, 45), "Рис. 1. Устройство решения: оцифровка записки с открытки", font=f(GB, 34), fill=INK)
d.text((60, 95), "Стрелки направлены от вызывающего к вызываемому; номер = порядок вызовов", font=f(GI, 24), fill=GREY)

def box(x, y, w, h, title, lines, accent=GREEN, dash=False):
    d.rectangle([x, y, x + w, y + h], fill=(255, 253, 245), outline=accent, width=3)
    d.rectangle([x, y, x + w, y + 54], fill=accent)
    d.text((x + 16, y + 10), title, font=f(GB, 26), fill=(255, 253, 245))
    for i, l in enumerate(lines):
        d.text((x + 16, y + 70 + i * 34), l, font=f(G, 23), fill=INK)

def arrow(a, b, label, n, off=(0, -34)):
    d.line([a, b], fill=INK, width=4)
    import math
    ang = math.atan2(b[1] - a[1], b[0] - a[0])
    for s in (0.45, -0.45):
        d.line([b, (b[0] - 26 * math.cos(ang - s), b[1] - 26 * math.sin(ang - s))], fill=INK, width=4)
    mx, my = (a[0] + b[0]) // 2 + off[0], (a[1] + b[1]) // 2 + off[1]
    d.ellipse([mx - 18, my - 18, mx + 18, my + 18], fill=GREEN)
    d.text((mx - 7 if n < 10 else mx - 12, my - 16), str(n), font=f(GB, 24), fill=(255, 253, 245))
    d.text((mx + 26, my - 14), label, font=f(GI, 22), fill=INK)

box(60, 200, 430, 250, "Студент", ["Консоль AWS, регион", "eu-central-1", "Вход: IAM-пользователь", "(не root, без ключей в коде)"])
box(60, 560, 430, 330, "CloudShell + AWS CLI", ["samples/card_print.jpg", "переменные окружения:", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN"], GREEN)
box(780, 200, 440, 250, "AWS STS", ["AssumeRole,", "сессия до 1 часа,", "три временных значения"], GREY)
box(1490, 200, 450, 250, "IAM: ind-text-reader", ["Allow rekognition:DetectText", "(ind-text-reader-policy)", "контроль: ind-text-denied", "только DetectLabels"], GREEN)
box(780, 560, 440, 330, "Amazon Rekognition", ["DetectText (eu-central-1)", "вход: байты JPEG/PNG, до 5 МБ", "до 100 слов на изображение", "выход: LINE / WORD,", "Confidence, BoundingBox"], GREEN)
box(1490, 560, 450, 330, "Результат", ["note.txt (текст записки)", "JSON с рамками и уверенностью", "картинка с рамками LINE"], GREY)

arrow((275, 450), (275, 560), "открыть CloudShell", 1, (-120, 0))
arrow((490, 300), (780, 300), "sts assume-role", 2, (-20, -34))
arrow((1220, 320), (1490, 320), "", 3, (0, 0))
d.text((1228, 350), "trust-политика", font=f(GI, 22), fill=INK)
d.text((1228, 378), "проверяет вход", font=f(GI, 22), fill=INK)
arrow((780, 430), (490, 600), "", 4, (-20, 0))
d.text((500, 395), "ключи сессии -> env", font=f(GI, 22), fill=INK)
arrow((490, 740), (780, 740), "detect-text", 5, (-10, -40))
arrow((1220, 740), (1490, 740), "JSON", 6, (-10, -40))
d.text((60, 930), "Права только через роль. Ключи не сохраняются в файлах: проверка grep по ~/.aws и по репозиторию.", font=f(GI, 22), fill=RED)
im.save("report/scheme.png")
