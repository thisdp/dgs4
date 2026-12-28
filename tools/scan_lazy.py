import io, os, re, sys

ROOT = r"E:\MTA-Server-DGS\mods\deathmatch\resources\[dgs4]\dgs4"
XML = os.path.join(ROOT, "dgsComponents.xml")
ANNOT = re.compile(r"@dgsLazy\b")
NAME = re.compile(r'^\s*(?:function\s+([A-Za-z0-9_]+)\s*\(|class\s+"([A-Za-z0-9_]+)")', re.M)

skip_dirs = {"old_dgs", "tests", ".git", "utils", "preprocessor"}

def scan():
    mapping = {}
    dup = {}
    for base, dirs, files in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in skip_dirs]
        for fn in files:
            if not fn.endswith(".lua"):
                continue
            path = os.path.join(base, fn)
            try:
                text = io.open(path, encoding="utf-8", errors="replace").read()
            except OSError:
                continue
            idx = 0
            while True:
                m = ANNOT.search(text, idx)
                if not m:
                    break
                idx = m.end()
                tail = text[idx:]
                # allow comments/blank lines, look ahead at most 6 lines
                lines = tail.splitlines()[:6]
                name = None
                for line in lines:
                    lm = NAME.match(line)
                    if lm:
                        name = lm.group(1) or lm.group(2)
                        break
                if not name:
                    print(f"[warn] {path}: @dgsLazy 后 6 行内没有 function/class")
                    continue
                rel = os.path.relpath(path, ROOT).replace("\\", "/")
                if rel in mapping and mapping[rel] != name:
                    dup.setdefault(rel, [mapping[rel]]).append(name)
                mapping[rel] = name
    return mapping, dup

def update_xml(mapping):
    text = io.open(XML, encoding="utf-8").read()
    stats = {"added": 0, "updated": 0, "removed": 0, "kept": 0}
    seen = set()

    def repl(m):
        attrs = m.group(1)
        srcm = re.search(r'src="([^"]+)"', attrs)
        if not srcm:
            return m.group(0)
        src = srcm.group(1).replace("\\", "/")
        seen.add(src)
        want = mapping.get(src)
        has = re.search(r'\bwake="([^"]*)"', attrs)
        if want:
            if has:
                if has.group(1) == want:
                    stats["kept"] += 1
                    return m.group(0)
                stats["updated"] += 1
                attrs2 = attrs[:has.start()] + f'wake="{want}"' + attrs[has.end():]
                return m.group(0).replace(attrs, attrs2, 1)
            stats["added"] += 1
            return m.group(0).replace(attrs, attrs + f' wake="{want}"', 1)
        if has:
            stats["removed"] += 1
            attrs2 = attrs[:has.start()] + attrs[has.end():]
            attrs2 = re.sub(r"\s{2,}", " ", attrs2).rstrip()
            return m.group(0).replace(attrs, attrs2, 1)
        return m.group(0)

    text2 = re.sub(r'<script\s+([^>]*?)/>', repl, text)
    io.open(XML, "w", encoding="utf-8", newline="\n").write(text2)
    return stats, seen

def main():
    mapping, dup = scan()
    for rel, names in dup.items():
        print(f"[warn] {rel}: 多个 @dgsLazy 名称 {names}，取最后一个")
    stats, seen = update_xml(mapping)
    print(f"scanned annotated scripts: {len(mapping)}")
    print(f"wake added={stats['added']} updated={stats['updated']} removed={stats['removed']} kept={stats['kept']}")
    missing = sorted(set(mapping) - seen)
    if missing:
        print("[warn] 有注解但 dgsComponents.xml 里没有对应 <script>：")
        for m in missing:
            print("   ", m)

if __name__ == "__main__":
    main()
