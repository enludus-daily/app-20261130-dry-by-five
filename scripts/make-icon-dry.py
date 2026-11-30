#!/usr/bin/env python3
"""ほしもの日和のアイコン（1024x1024、透過なし）。晴れの空・お日さま・物干しざお・赤いシャツと黄色いタオル・上に赤白の傘。
使い方: /usr/bin/python3 scripts/make-icon-dry.py（Pillow が要る）"""
import os
from PIL import Image, ImageDraw

S = 2048
OUT = os.path.join(os.path.dirname(__file__), "..", "App", "Resources", "Assets.xcassets", "AppIcon.appiconset", "AppIcon.png")


def main():
    img = Image.new("RGB", (S, S))
    d = ImageDraw.Draw(img)
    for y in range(S):
        k = y / S
        c = tuple(int(a + (b - a) * k) for a, b in zip((63, 155, 224), (191, 230, 255)))
        d.line([(0, y), (S, y)], fill=c)
    # お日さま
    d.ellipse((1380, 170, 1860, 650), fill=(255, 241, 196))
    d.ellipse((1460, 250, 1780, 570), fill=(255, 201, 60))
    # 雲
    for box in [(160, 300, 760, 560), (330, 180, 650, 500), (520, 250, 840, 540)]:
        d.ellipse(box, fill=(255, 255, 255))
    # 物干しざお
    d.rounded_rectangle((120, 1000, 1928, 1060), radius=30, fill=(143, 163, 184))
    d.rounded_rectangle((120, 990, 1928, 1030), radius=20, fill=(233, 241, 247))
    # シャツ（赤）
    ink = (22, 49, 80)
    shirt = [(380, 1030), (900, 1030), (1060, 1150), (960, 1340), (880, 1290), (880, 1760), (400, 1760), (400, 1290), (320, 1340), (220, 1150)]
    d.polygon([(x + 14, y + 22) for x, y in shirt], fill=(40, 70, 110))
    d.polygon(shirt, fill=(229, 83, 61), outline=ink, width=14)
    # タオル（黄）
    d.rounded_rectangle((1140 + 14, 1030 + 22, 1680 + 14, 1640 + 22), radius=40, fill=(40, 70, 110))
    d.rounded_rectangle((1140, 1030, 1680, 1640), radius=40, fill=(244, 196, 48), outline=ink, width=14)
    d.rectangle((1160, 1450, 1660, 1500), fill=(255, 250, 230))
    # 洗濯ばさみ
    for x in (440, 820, 1200, 1600):
        d.rounded_rectangle((x - 26, 960, x + 26, 1110), radius=16, fill=(224, 168, 106), outline=(142, 91, 46), width=8)
    # 傘（シャツの上）
    d.line((640, 700, 640, 1000), fill=(142, 91, 46), width=22)
    d.pieslice((300, 520, 980, 1000), 180, 360, fill=(229, 83, 61), outline=ink, width=14)
    d.polygon([(640, 520), (470, 760), (560, 760)], fill=(255, 255, 255))
    d.polygon([(640, 520), (720, 760), (810, 760)], fill=(255, 255, 255))
    # 下の手すり
    d.rectangle((0, 1860, S, S), fill=(231, 237, 242))
    d.rectangle((0, 1840, S, 1890), fill=(140, 157, 176))
    img.resize((1024, 1024), Image.LANCZOS).save(OUT)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
