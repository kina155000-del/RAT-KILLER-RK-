#!/usr/bin/env python3
"""Patch the exported Godot Android template for controller-only TV launchers."""
from __future__ import annotations

import argparse
from pathlib import Path
import xml.etree.ElementTree as ET
from PIL import Image, ImageDraw, ImageFont

ANDROID = "http://schemas.android.com/apk/res/android"
A = "{" + ANDROID + "}"
ET.register_namespace("android", ANDROID)
ET.register_namespace("tools", "http://schemas.android.com/tools")


def patch_manifest(path: Path) -> None:
    tree = ET.parse(path)
    root = tree.getroot()
    application = root.find("application")
    if application is None:
        raise ValueError("Missing Android application")
    for feature in ("android.hardware.touchscreen", "android.software.leanback", "android.hardware.gamepad"):
        item = root.find(f"uses-feature[@{A}name='{feature}']")
        if item is None:
            item = ET.Element("uses-feature", {A+"name":feature})
            root.insert(list(root).index(application), item)
        item.set(A+"required", "false")
    application.set(A+"banner", "@drawable/rk_tv_banner")
    main = next((act for act in application.findall("activity") if act.get(A+"name","").endswith("GodotApp")), None)
    if main is None:
        raise ValueError("Missing GodotApp activity")
    main.set(A+"banner", "@drawable/rk_tv_banner")
    launch = next((f for f in main.findall("intent-filter") if f.find(f"action[@{A}name='android.intent.action.MAIN']") is not None), None)
    if launch is None:
        raise ValueError("Missing MAIN intent-filter")
    for name in ("android.intent.category.LAUNCHER", "android.intent.category.LEANBACK_LAUNCHER"):
        if launch.find(f"category[@{A}name='{name}']") is None:
            ET.SubElement(launch, "category", {A+"name":name})
    ET.indent(tree, space="    ")
    tree.write(path, encoding="utf-8", xml_declaration=True)


def make_banner(path: Path, variant: str) -> None:
    """320x180 original RK launcher graphic, not a gameplay screenshot."""
    path.parent.mkdir(parents=True, exist_ok=True)
    im = Image.new("RGB", (320,180), "#101719")
    draw = ImageDraw.Draw(im)
    draw.polygon([(0,180),(100,0),(159,0),(60,180)], fill="#26312e")
    draw.rectangle((0,170,320,180), fill="#f4c441")
    font_path = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
    if not Path(font_path).is_file():
        raise FileNotFoundError("Install fonts-dejavu-core")
    logo = ImageFont.truetype(font_path, 65)
    title = ImageFont.truetype(font_path, 24)
    subtitle = ImageFont.truetype(font_path, 16)
    draw.text((13,44),"RK",font=logo,fill="#f4c441")
    draw.text((151,43),"RAT",font=title,fill="#f4f4e9")
    draw.text((151,75),"KILLER",font=title,fill="#f4f4e9")
    draw.text((151,117),"FIRE TV" if variant=="fire" else "ANDROID TV",font=subtitle,fill="#a4b2b1")
    im.save(path)


def main() -> None:
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("build_path",type=Path)
    p.add_argument("--variant",choices=("android","fire"),default="android")
    args=p.parse_args()
    patch_manifest(args.build_path/"AndroidManifest.xml")
    for density in ("drawable","drawable-xhdpi"):
        make_banner(args.build_path/f"res/{density}/rk_tv_banner.png",args.variant)


if __name__=="__main__":
    main()
