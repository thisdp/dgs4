#!/usr/bin/env python3
"""Minimize a seed while preserving its exact cmp.py difference mask."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[2]


def run(args, log, **kw):
    with log.open("w", encoding="utf-8") as sink:
        subprocess.run(args, cwd=ROOT, stdout=sink, stderr=subprocess.STDOUT, timeout=120,
                       check=True, **kw)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("seed", type=int)
    cli.add_argument("--sim-dir", type=Path, default=ROOT.parent/"sim")
    cli.add_argument("--out", type=Path)
    cli.add_argument("--coverage", choices=("base","tabs-menu"), default="base")
    cli.add_argument("--budget", type=int, default=300, help="maximum candidate renders")
    a = cli.parse_args()
    if not 0<=a.seed<=2147483645 or a.budget<1:
        cli.error("invalid seed or budget")
    sim = a.sim_dir.resolve()
    out = (a.out or ROOT/".sim"/f"fuzz-screen-{a.seed}").resolve()
    out.mkdir(parents=True,exist_ok=True)
    if any(out.iterdir()):
        cli.error(f"output directory is not empty: {out}")
    env=dict(os.environ, SVG2RAW=str(sim/"svg2raw"),
             SIM_MOUNTS=f"/out/={out}/;/s/={sim}/;/w/={ROOT}/")

    def lua(*cmd):
        return ["docker","run","--rm","--network","none","-u",str(os.getuid()),
                "-v",f"{ROOT}:/w:ro","-v",f"{sim}:/s:ro","-v",f"{out}:/out",
                "-w","/w","-e","DGS3=/s/dgs3","lfd-luac:local","lua5.1","tests/fuzz/pixel.lua",
                cmd[0],str(a.seed),*cmd[1:]]

    def docker_path(p):
        return "/out/"+str(p.relative_to(out))

    def draw(directory, lines):
        plan = directory/"ops.lua"
        plan.write_text("".join(lines),encoding="utf-8")
        run(lua("render",docker_path(plan),docker_path(directory/"image")),directory/"lua.log")
        if not all((directory/f"image_dgs{v}/assets.json").is_file() for v in (3,4)):
            return None       # 已知行为分叉或 DGS3 报错，不把它当作相同画面
        for v in (3,4):
            run([sys.executable,str(ROOT/"tests/sim/render.py"),str(directory/f"image_dgs{v}")],
                directory/f"render-{v}.log",env=env)
        with Image.open(directory/"image_dgs3/last.png") as x, Image.open(directory/"image_dgs4/last.png") as y:
            diff=ImageChops.difference(x.convert("RGB"),y.convert("RGB")).convert("L")
            mask=diff.point(lambda intensity: 255 if intensity>6 else 0)
            return mask.getbbox(),mask.size,mask.tobytes()

    run(lua("plan","/out/ops.lua","",a.coverage),out/"plan.log")
    ops=(out/"ops.lua").read_text(encoding="utf-8").splitlines(keepends=True)
    original=out/"original"
    original.mkdir()
    target=draw(original,ops)
    if target is None:
        cli.error(f"seed {a.seed} has no comparable final frame")
    if target[0] is None:
        print(f"seed {a.seed}: no visible difference")
        return 0

    subset,parts,runs,complete = ops,2,0,False
    while len(subset)>1 and runs<a.budget:
        size=(len(subset)+parts-1)//parts
        for i in range(0,len(subset),size):
            candidate = subset[:i]+subset[i+size:]
            if not candidate:
                continue
            runs+=1
            with tempfile.TemporaryDirectory(dir=out,prefix="candidate-") as tmp:
                result=draw(Path(tmp),candidate)
            if result==target:
                subset,parts=candidate,max(2,parts-1)
                break
            if runs>=a.budget:
                break
        else:
            if parts>=len(subset):
                complete=True
                break
            parts=min(len(subset),2*parts)
    complete = complete or len(subset)==1
    reduced=out/"reduced"
    reduced.mkdir()
    if draw(reduced,subset)!=target:
        raise RuntimeError("difference did not reproduce after minimization")
    for directory in (original,reduced):
        result=subprocess.run([sys.executable,str(sim/"cmp.py"),"image_dgs3","image_dgs4","last"],
                              cwd=directory,text=True,capture_output=True,check=True,timeout=90)
        (directory/"cmp.txt").write_text(result.stdout,encoding="utf-8")
    run(lua("scene",docker_path(reduced/"ops.lua"),"/out/repro.lua",docker_path(reduced/"image.status")),out/"scene.log")
    summary={"seed":a.seed,"original":len(ops),"reduced":len(subset),
             "attempts":runs,"one_minimal":complete,"bbox":target[0]}
    (out/"summary.json").write_text(json.dumps(summary,indent=2)+"\n",encoding="utf-8")
    print(json.dumps(summary))
    return 0


if __name__=="__main__":
    sys.exit(main())
