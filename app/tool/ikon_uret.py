#!/usr/bin/env python3
"""Uygulama ikonunu tüm platformlar için üretir. Kullanım: python3 tool/ikon_uret.py (app klasöründe)"""
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

YESIL = (14, 107, 82)
BEYAZ = (255, 255, 255)
SARI = (242, 181, 68)
ASKI = (159, 216, 194)
KAYNAK = 2048


def terazi(boyut, olcek=1.0, zemin=YESIL, koseli=False):
    """Terazi çizer. olcek: simgenin kapladığı oran; koseli: Android eski ikon için yuvarlak köşe."""
    s = KAYNAK
    img = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if zemin is not None:
        if koseli:
            d.rounded_rectangle((0, 0, s - 1, s - 1), radius=s * 0.22, fill=zemin)
        else:
            d.rectangle((0, 0, s, s), fill=zemin)

    def n(x, y):
        return (s / 2 + (x - .5) * s * olcek, s / 2 + (y - .5) * s * olcek)

    def kutu(x0, y0, x1, y1, r, renk):
        (a, b), (c, e) = n(x0, y0), n(x1, y1)
        d.rounded_rectangle((a, b, c, e), radius=r * s * olcek, fill=renk)

    def cizgi(p, q, w, renk):
        d.line([n(*p), n(*q)], fill=renk, width=int(w * s * olcek))

    def daire(x, y, r, renk):
        (a, b), (c, e) = n(x - r, y - r), n(x + r, y + r)
        d.ellipse((a, b, c, e), fill=renk)

    # Askılar ve kefeler: dengede, ikisi aynı hizada
    for x in (.215, .785):
        cizgi((x, .29), (x - .125, .60), .022, ASKI)
        cizgi((x, .29), (x + .125, .60), .022, ASKI)
        (a, b), (c, e) = n(x - .165, .60 - .165), n(x + .165, .60 + .165)
        d.pieslice((a, b, c, e), 0, 180, fill=SARI)
    # Sol kefede ürün (elma), sağda para: stok ve hesap aynı terazide, adalet simgesine benzemez
    daire(.215 - .03, .53, .062, BEYAZ)
    daire(.215 + .03, .53, .062, BEYAZ)
    cizgi((.215, .475), (.235, .435), .018, BEYAZ)
    daire(.785, .525, .08, BEYAZ)
    yazi = ImageFont.truetype('assets/fonts/Manrope-800.ttf', int(.125 * s * olcek))
    d.text(n(.785, .525), '₺', font=yazi, fill=YESIL, anchor='mm')
    # Gövde
    kutu(.46, .22, .54, .80, .02, BEYAZ)
    kutu(.30, .74, .70, .82, .04, BEYAZ)
    kutu(.17, .25, .83, .32, .035, BEYAZ)
    daire(.5, .20, .055, SARI)
    return img.resize((boyut, boyut), Image.LANCZOS)


def yaz(img, yol, seffaf=True):
    yol = Path(yol)
    yol.parent.mkdir(parents=True, exist_ok=True)
    (img if seffaf else img.convert('RGB')).save(yol)


# Android: eski sürümler için hazır ikon, 8.0+ için zemin + simge (uyarlanabilir)
for ad, olcu in {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}.items():
    yaz(terazi(int(48 * olcu), .86, koseli=True), f'android/app/src/main/res/mipmap-{ad}/ic_launcher.png')
    yaz(terazi(int(108 * olcu), .56, zemin=None), f'android/app/src/main/res/mipmap-{ad}/ic_launcher_foreground.png')
kok = Path('android/app/src/main/res')
(kok / 'mipmap-anydpi-v26').mkdir(exist_ok=True)
(kok / 'mipmap-anydpi-v26/ic_launcher.xml').write_text("""<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
""")
(kok / 'values/ic_launcher_background.xml').write_text("""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#0E6B52</color>
</resources>
""")

# iOS: köşeleri sistem yuvarlar, saydamlık kabul edilmez
kume = Path('ios/Runner/Assets.xcassets/AppIcon.appiconset')
for g in json.loads((kume / 'Contents.json').read_text())['images']:
    taban = float(g['size'].split('x')[0])
    kat = int(g['scale'].rstrip('x'))
    yaz(terazi(round(taban * kat), .86), kume / g['filename'], seffaf=False)

# Web
yaz(terazi(192, .86, koseli=True), 'web/icons/Icon-192.png')
yaz(terazi(512, .86, koseli=True), 'web/icons/Icon-512.png')
yaz(terazi(192, .62), 'web/icons/Icon-maskable-192.png')
yaz(terazi(512, .62), 'web/icons/Icon-maskable-512.png')
yaz(terazi(64, .86, koseli=True), 'web/favicon.png')

# Uygulama içi (giriş ekranı)
yaz(terazi(512, .86, koseli=True), 'assets/gorseller/logo.png')
