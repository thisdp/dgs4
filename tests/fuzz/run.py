#!/usr/bin/env python3
"""Launch the independent DGS simulators, render final frames, and group findings."""
import argparse
import collections
import concurrent.futures as cf
import json
import hashlib
import os
from pathlib import Path
import subprocess
import struct
import sys

ROOT = Path(__file__).resolve().parents[2]


def command(argv, log, env=None, timeout=600):
    with log.open("w", encoding="utf-8") as stream:
        subprocess.run(argv, cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT,
                       check=True, timeout=timeout)


def replay_inputs():
    tracked = subprocess.check_output(["git","ls-files","-z"],cwd=ROOT).decode().split("\0")
    fuzz = {"tests/fuzz/"+n+".lua" for n in ("fuzz","getters","known","plan")}
    return [n for n in tracked if n and (
        n in fuzz or n.startswith("tests/sim/") or not n.startswith(("tests/","docs/","old_dgs/")))]


def digest_inputs(files, base):
    digest = hashlib.sha256()
    for name in sorted(files):
        path=base/name
        if path.is_file():
            digest.update(os.fsencode(name)+b"\0")
            with path.open("rb") as stream:
                for block in iter(lambda:stream.read(1<<20),b""):
                    digest.update(block)
    return digest.hexdigest()


def completed_seed(out,seed,screens):
    p=out/f"{seed}.tsv"
    if not p.is_file():
        return False
    data=p.read_bytes()
    if not data.endswith(b"\n"):
        return False
    lines=data.decode("utf-8","replace").splitlines()
    header=lines[0].split("\t")
    if len(header)<8 or header[:2]!=["seed",str(seed)] or header[6] not in {
        "known-state","dgs3-error","before-dgs3-error","ready","not-requested"}:
        return False
    if not all(len(row.split("\t"))==5 for row in lines[1:]):
        return False
    if screens and header[6] in ("ready","before-dgs3-error"):
        return all((out/f"{seed}_dgs{v}/ops.json").is_file() for v in (3,4))
    return not screens or header[6] in ("known-state","dgs3-error")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sim-dir", type=Path, default=ROOT.parent / "sim")
    parser.add_argument("--first", type=int, default=1)
    parser.add_argument("--count", type=int, default=200)
    parser.add_argument("--jobs", type=int, default=3)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--resume", action="store_true", help="recover only missing or incomplete seed outputs")
    parser.add_argument("--adopt-revision", metavar="REV",
                        help="adopt this operator-confirmed interrupted run after verifying its replay revision")
    parser.add_argument("--no-screens", action="store_true", help="quick probe; do not capture or compare images")
    parser.add_argument("--reduce", nargs="?", const="first", metavar="KEY",
                        help="minimize one signature (default first); requires --count 1")
    parser.add_argument("--reduce-samples", type=int, default=3,
                        help="自动缩短若干种行为差异；单种子 --reduce 可指定任意差异")
    parser.add_argument("--coverage", choices=("base","tabs-menu"), default="base")
    parser.add_argument("--batch-render", action="store_true", help="reuse Wine/Xvfb across final frames")
    args = parser.parse_args()
    if not (0 <= args.first <= 2147483645 and 1 <= args.count and args.first+args.count <= 2147483646 and 1 <= args.jobs <= 16 and 0 <= args.reduce_samples <= 100):
        parser.error("seed range/count/jobs out of bounds")
    if args.reduce and args.count != 1:
        parser.error("--reduce requires --count 1")
    sim = args.sim_dir.resolve()
    out = (args.out or ROOT / ".sim" / f"fuzz-{args.first}-{args.count}").resolve()
    if not (sim / "dgs3/meta.xml").is_file():
        parser.error(f"could not find DGS3 in {sim}")
    out.mkdir(parents=True, exist_ok=True)
    nonempty = any(out.iterdir())
    if nonempty and not args.resume:
        parser.error(f"output directory is not empty: {out}")
    if args.adopt_revision and not args.resume:
        parser.error("--adopt-revision requires --resume")
    seeds = range(args.first, args.first+args.count)
    path=out/"run-config.json"
    inputs=replay_inputs()
    reference=sim/"dgs3"
    ref_files=[str(x.relative_to(reference)) for x in reference.rglob("*") if x.is_file()]
    identity={"first":args.first,"count":args.count,"coverage":args.coverage,
              "screens":not args.no_screens,"reduce":args.reduce,
              "replay_sha256":digest_inputs(inputs,ROOT),
              "dgs3_sha256":digest_inputs(ref_files,reference)}
    if path.is_file():
        if identity!=json.loads(path.read_text(encoding="utf-8")):
            parser.error("resume replay sources or seed options do not match")
    else:
        if nonempty:
            if not args.adopt_revision or (out/"summary.json").exists():
                parser.error("only interrupted, operator-confirmed runs may be adopted")
            revision=subprocess.check_output(["git","rev-parse","--verify",args.adopt_revision+"^{commit}"],
                                             cwd=ROOT,text=True).strip()
            if subprocess.run(["git","diff","--quiet",revision,"--",*inputs],cwd=ROOT).returncode:
                parser.error("adopted revision does not match current replay inputs")
            if any(not f.stem.isdigit() or int(f.stem) not in seeds for f in out.glob("*.tsv")):
                parser.error("adopted output contains seed records outside the requested range")
        path.write_text(json.dumps(identity,indent=2)+"\n",encoding="utf-8")
    missing=[s for s in seeds if not completed_seed(out,s,not args.no_screens)
             or args.reduce and not (out/f"{s}-repro.lua").is_file()]
    ranges=[]
    for seed in missing:
        if ranges and ranges[-1][1]<5 and seed==sum(ranges[-1]):
            start,count=ranges[-1]
            ranges[-1]=(start,count+1)
        else:
            ranges.append((seed,1))
    docker = ["docker", "run", "--rm", "--network", "none", "-u", str(os.getuid()),
              "-v", f"{ROOT}:/w:ro", "-v", f"{out}:/out", "-v", f"{sim}:/s:ro",
              "-w", "/w", "-e", "DGS3=/s/dgs3", "lfd-luac:local", "lua5.1", "tests/fuzz/fuzz.lua", "/out"]

    def run_batch(pair):
        start,count = pair
        argv = docker + [str(start), str(count), "none" if args.no_screens else "screens"]
        argv += ["reduce" if args.reduce else "", args.reduce or "", args.coverage]
        log = out / f"lua-{start}.log"
        command(argv, log)
        print(f"steps {start}–{start+count-1}", flush=True)

    env = dict(os.environ, SVG2RAW=str(sim/"svg2raw"),
               SIM_MOUNTS=f"/out/={out}/;/s/={sim}/;/w/={ROOT}/")

    def directories(seed):
        return [out/f"{seed}_dgs{v}" for v in (3,4)]

    def prepare(seed):
        for directory in directories(seed):
            # Discard only a prior, generated scratch output before an independent retry.
            (directory/"last.out").unlink(missing_ok=True)
            command([sys.executable, str(ROOT/"tests/sim/render.py"), str(directory)],
                    directory/"prepare.log", dict(env, SIM_PREPARE_ONLY="1"), timeout=120)
        return seed

    def render(seed):
        for directory in directories(seed):
            # Discard only a prior, generated scratch output before an independent retry.
            (directory/"last.out").unlink(missing_ok=True)
            command([sys.executable, str(ROOT/"tests/sim/render.py"), str(directory)],
                    directory/"render.log", env, timeout=120)
        return compare(seed)

    def compare(seed):
        status=out/f"compare-{seed}"/"result.txt"
        if status.is_file() and (status.parent/"cmp"/"last.png").is_file():
            return seed,status.read_text(encoding="utf-8").strip()
        dirs = directories(seed)
        for directory in dirs:
            if not (directory/"last.png").is_file():
                raise RuntimeError(f"no image in {directory}")
        comparison = out/f"compare-{seed}"
        comparison.mkdir(exist_ok=True)
        for directory in dirs:
            link=comparison/directory.name
            if not link.is_symlink(): link.symlink_to(directory, target_is_directory=True)
        r = subprocess.run([sys.executable, str(sim/"cmp.py"), *(p.name for p in dirs), "last"],
                           cwd=comparison, text=True, capture_output=True, check=True, timeout=90)
        print(f"image {seed}: {r.stdout.strip()}", flush=True)
        if "不同像素" not in r.stdout:
            raise RuntimeError(f"cmp.py did not compare seed {seed}: {r.stdout}")
        status.write_text(r.stdout,encoding="utf-8")
        return seed,r.stdout.strip()

    def run_player(batch):
        from PIL import Image
        here = ROOT/"tests/sim"
        dirs = [directory for seed in batch for directory in directories(seed)]
        script = """set -e
        cp /s/player.exe /fxc2/player.exe
        xvfb-run -a bash -c '
            for d in "$@"; do
                (cd "/w/$d" && wine /fxc2/player.exe run.txt && chown -R "$HOST_UID" .) || exit 1
            done
        ' render "$@"
        status=$?
        exit "$status"
        """
        argv = ["docker", "run", "--rm", "--network", "none", "-v", f"{out}:/w",
                "-v", f"{here}:/s:ro", "-e", "LIBGL_ALWAYS_SOFTWARE=1", "-e", "WINEDEBUG=-all",
                "-e", f"HOST_UID={os.getuid()}", env.get("SIM_IMAGE","zz-fxr"), "bash", "-c",
                script, "batch", *(p.name for p in dirs)]
        try:
            command(argv, out/f"player-{batch[0]}.log", timeout=300)
        except subprocess.SubprocessError:
            print(f"player batch {batch[0]} unavailable; retrying incomplete frames individually",flush=True)
        results=[]
        for seed in batch:
            try:
                shots=[]
                for directory in directories(seed):
                    path=directory/"last.out"
                    if not path.is_file():
                        break
                    raw=path.read_bytes()
                    if len(raw)<8:
                        break
                    w,h=struct.unpack("<ii",raw[:8])
                    if not (0 < w <= 4096 and 0 < h <= 4096 and len(raw)==8+w*h*4):
                        break
                    shots.append((directory,(w,h),raw[8:]))
                if len(shots)!=2:
                    results.append(render(seed))
                    continue
                for directory,size,pixels in shots:
                    Image.frombytes("RGBA",size,pixels,"raw","BGRA").convert("RGB").save(directory/"last.png")
                    for p in directory.iterdir():
                        if p.suffix in {".raw",".out"}:
                            p.unlink()
                results.append(compare(seed))
            except (subprocess.SubprocessError, OSError, ValueError, RuntimeError) as exc:
                failures.append(("render", f"seed {seed}: {exc}"))
                print(f"render seed {seed}: {exc}", file=sys.stderr, flush=True)
        return results

    def collect(phase, work, tasks, pool):
        result=[]
        for future in cf.as_completed({pool.submit(work,t):t for t in tasks}):
            try:
                result.append(future.result())
            except Exception as exc:
                failure = (phase, str(exc))
                print(*failure, file=sys.stderr, flush=True)
                failures.append(failure)
        return result

    failures=[]
    with cf.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        collect("steps",run_batch,ranges,pool)
        images = {}
        if not args.no_screens:
            available = []
            for s in seeds:
                comp=out/f"compare-{s}"
                if (comp/"result.txt").is_file() and (comp/"cmp"/"last.png").is_file():
                    images[s]=(comp/"result.txt").read_text(encoding="utf-8").strip()
                elif all((d/"assets.json").is_file() for d in directories(s)):
                    available.append(s)
            if args.batch_render and available:
                # Prepare one scene first: render.py can build player.exe on a fresh checkout.
                head, *rest = available
                ready = sorted(collect("prepare",prepare,[head],pool) + collect("prepare",prepare,rest,pool))
                batches = [ready[i:i+16] for i in range(0,len(ready),16)]
                images.update(pair for result in collect("player",run_player,batches,pool) for pair in result)
            else:
                images.update(collect("render",render,available,pool))
    groups=collections.defaultdict(lambda: {"seeds": 0})
    completed,total_steps,total_probes=0,0,0
    skipped={}
    prefix_frames={}
    planned_screens=0
    for seed in seeds:
        source=out/f"{seed}.tsv"
        if not completed_seed(out,seed,not args.no_screens):
            continue
        lines=source.read_text(encoding="utf-8",errors="replace").splitlines()
        header = lines.pop(0).split("\t")
        completed += 1
        total_steps += int(header[3])
        total_probes += int(header[5])
        if len(header)>6 and header[6] in ("known-state","dgs3-error"):
            skipped[seed]={"status":header[6],"reason":header[7] if len(header)>7 else ""}
        elif not args.no_screens:
            planned_screens += 1
            if len(header)>6 and header[6]=="before-dgs3-error":
                prefix_frames[seed]=header[7] if len(header)>7 else ""
        for line in lines:
            key,step,a,b,op = line.split("\t")
            g=groups[key]
            g["seeds"]+=1
            if "example" not in g:
                g["example"] = {"seed": seed, "step": int(step), "dgs3": a, "dgs4": b, "operation": op}
    reductions = {}
    if not args.reduce and args.count >= 20 and args.reduce_samples:
        examples = sorted(groups, key=lambda k: (-groups[k]["seeds"], k))
        selected = []
        for prefix in ("event:onDgsCreate", "error:", "order", "get:"):
            candidate = next((k for k in examples if k.startswith(prefix) and k not in selected), None)
            if candidate:
                selected.append(candidate)
        selected += [k for k in examples if k not in selected]
        for i,key in enumerate(selected[:args.reduce_samples],1):
            seed = groups[key]["example"]["seed"]
            folder = out/"repros"/str(i)
            folder.mkdir(parents=True)
            argv = docker[:-1]+[f"/out/repros/{i}",str(seed),"1","none","reduce",key,args.coverage]
            try:
                command(argv,folder/"reduce.log",timeout=120)
                script = folder/f"{seed}-repro.lua"
                if not script.is_file():
                    raise RuntimeError(f"no reduced scene written: {key}")
                reductions[key] = str(script.relative_to(out))
                print(f"repro {key}: {reductions[key]}",flush=True)
            except (subprocess.SubprocessError, RuntimeError) as exc:
                failures.append(("reduce",str(exc)))
                print("reduce",exc,file=sys.stderr,flush=True)
    summary = {"coverage":args.coverage, "first": args.first, "requested": args.count, "completed": completed,
               "steps": total_steps, "getter_pairs": total_probes, "screen_count": len(images),
               "groups": groups, "images": images, "screen_skips": skipped, "screen_prefixes": prefix_frames, "screen_planned": planned_screens, "reductions": reductions, "failures": failures}
    (out/"summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    print(f"{completed}/{args.count} seeds | {total_steps} operations | {total_probes} getter pairs | "
          f"{len(images)}/{planned_screens} eligible screenshots compared | {len(skipped)} excluded | {len(groups)} difference keys")
    return 0 if completed==args.count and (args.no_screens or len(images)==planned_screens) and not failures else 1


if __name__ == "__main__":
    sys.exit(main())
