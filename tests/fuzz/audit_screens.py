#!/usr/bin/env python3
"""Produce crops and a review sheet for the seeds with visible differences."""
import argparse
import csv
import json
from pathlib import Path
import re

from PIL import Image, ImageDraw

BOUNDS = re.compile(r"范围 \((\d+), (\d+), (\d+), (\d+)\)$")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("batch", type=Path, help="fuzz output directory with summary.json")
    p.add_argument("--out", type=Path)
    args = p.parse_args()
    root = args.batch.resolve()
    out = (args.out or root/"audit").resolve()
    summary = json.loads((root/"summary.json").read_text(encoding="utf-8"))
    out.mkdir(parents=True, exist_ok=True)
    review = out/"review.tsv"
    if review.exists():
        p.error(f"{review} exists; choose another directory to preserve notes")
    crops = []
    rows = []
    for number,text in sorted(summary["images"].items(),key=lambda pair:int(pair[0])):
        bounds = BOUNDS.search(text)
        if not bounds:
            if not text.endswith("范围 None"):
                raise ValueError(f"unrecognized cmp.py result for seed {number}: {text}")
            continue
        x0,y0,x1,y1 = map(int,bounds.groups())
        tiles=[]
        for version in (3,4):
            with Image.open(root/f"{number}_dgs{version}"/"last.png") as im:
                rect = (max(0,x0-10),max(0,y0-10),min(im.width,x1+10),min(im.height,y1+10))
                cropped = im.convert("RGB").crop(rect)
                factor = min(3, 295/cropped.width, 150/cropped.height)
                tiles.append(cropped.resize((max(1,round(cropped.width*factor)),
                                             max(1,round(cropped.height*factor))), Image.Resampling.NEAREST))
        tile = Image.new("RGB",(640,184),(39,45,52))
        label = f"{number}   {x0},{y0}→{x1},{y1}".replace("→","-")
        if number in summary.get("screen_prefixes",{}):
            label += "  prefix before DGS3 error"
        draw = ImageDraw.Draw(tile)
        draw.text((6,5),label,fill="white")
        draw.text((6,22),"DGS3",fill="white")
        draw.text((326,22),"DGS4",fill="white")
        for i,im in enumerate(tiles):
            first_x = 6+320*i
            tile.paste(im,(first_x,34))
        crop_path = out/f"{number}.png"
        tile.save(crop_path)
        crops.append(crop_path)
        rows.append((number,f"{x0},{y0},{x1},{y1}",
                     "before-dgs3-error" if number in summary.get("screen_prefixes",{}) else "final",
                     crop_path.name,"","",""))
    with review.open("x",encoding="utf-8",newline="") as stream:
        writer = csv.writer(stream,delimiter="\t")
        writer.writerow(("seed","bounds","frame","crop","cause","disposition","reproducer"))
        writer.writerows(rows)
    for start in range(0,len(crops),8):
        sheet = Image.new("RGB",(1280,184*((min(8,len(crops)-start)+1)//2)))
        for i,path in enumerate(crops[start:start+8]):
            with Image.open(path) as tile:
                sheet.paste(tile,(640*(i%2),184*(i//2)))
        sheet.save(out/f"sheet-{start//8+1}.png")
    print(f"{len(rows)} visible differences, review: {review}")


if __name__ == "__main__":
    main()
