#!/usr/bin/env python3
"""Рисует рамки LINE (зелёные) и WORD (тонкие) из JSON DetectText поверх исходной открытки.
python3 scripts/draw_boxes.py image.jpg detect.json out.png"""
import json, sys
from PIL import Image, ImageDraw
img, js, out = sys.argv[1:4]
im = Image.open(img).convert("RGB"); W, H = im.size
d = ImageDraw.Draw(im)
for t in json.load(open(js))["TextDetections"]:
    pts = [(p["X"] * W, p["Y"] * H) for p in t["Geometry"]["Polygon"]]
    if t["Type"] == "LINE":
        d.polygon(pts, outline=(20, 90, 50), width=4)
    else:
        d.polygon(pts, outline=(200, 120, 30), width=1)
im.save(out)
