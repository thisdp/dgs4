#!/usr/bin/env python3
"""Verify that only comments changed compared with the base branch.

The base content is read from git (default ref: lfd). Checks:
  * Lua files: both versions are compiled with luac5.1 -s (Docker image
    lfd-luac:local) and the bytecode has to match byte for byte.  In
    addition the source with comments stripped has to match exactly.
  * .fx and .xml files: the source with comments stripped has to match
    exactly.
  * .py files: the AST dump has to match.
  * Every file in scope is scanned for remaining Chinese: Chinese in
    comments is an error, Chinese in strings is reported (and allowed).
"""

import argparse
import ast
import io
import os
import re
import shutil
import subprocess
import sys
import tempfile
import tokenize

SCOPE_DIRS = ("core", "utils", "compat", "plugin", "tests", "shader",
              "preprocessor", "tools")
ROOT_FILES = ("main.lua", "bootloader.lua", "update.lua",
              "dgsComponents.xml", "meta.xml")
EXTS = (".lua", ".py", ".fx")
SKIP_DIRS = ("tests/fuzz",)
# Files deferred to another session; they keep their Chinese comments for
# now and are reported as pending at the end.
PENDING = set()
# This checker itself is new in the working branch.
NEW_FILES = {"tests/check_comments.py"}

CJK_RE = re.compile("[\u3400-\u4dbf\u4e00-\u9fff]")
ANNOT_RE = re.compile(r"@[A-Za-z_][A-Za-z0-9_]*")
NUMBER_RE = re.compile(r"\d+(?:\.\d+)?")


def has_cjk(text):
    return bool(CJK_RE.search(text))


def line_of(src, pos):
    return src.count("\n", 0, pos) + 1


# ---------------------------------------------------------------- Lua lexer

LONG_OPEN = re.compile(r"\[(=*)\[")


class Token:
    __slots__ = ("kind", "start", "end", "text")

    def __init__(self, kind, start, end, text):
        self.kind = kind
        self.start = start
        self.end = end
        self.text = text


def scan_lua(src):
    """Split out comments and strings; everything else stays unclassified."""
    toks = []
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if c == "-" and i + 1 < n and src[i + 1] == "-":
            m = LONG_OPEN.match(src, i + 2)
            if m:
                close = "]" + m.group(1) + "]"
                k = src.find(close, m.end())
                k = n if k == -1 else k + len(close)
                toks.append(Token("lcomment", i, k, src[i:k]))
            else:
                k = src.find("\n", i + 2)
                k = n if k == -1 else k
                toks.append(Token("comment", i, k, src[i:k]))
            i = k
        elif c == "[":
            m = LONG_OPEN.match(src, i)
            if m:
                close = "]" + m.group(1) + "]"
                k = src.find(close, m.end())
                k = n if k == -1 else k + len(close)
                toks.append(Token("lstring", i, k, src[i:k]))
                i = k
            else:
                i += 1
        elif c in ('"', "'"):
            q = c
            j = i + 1
            while j < n:
                if src[j] == "\\":
                    j += 2
                elif src[j] == q:
                    j += 1
                    break
                elif src[j] == "\n":
                    break
                else:
                    j += 1
            toks.append(Token("string", i, j, src[i:j]))
            i = j
        else:
            i += 1
    return toks


def strip_lua_comments(src):
    out = []
    last = 0
    for t in scan_lua(src):
        if t.kind in ("comment", "lcomment"):
            out.append(src[last:t.start])
            last = t.end
    out.append(src[last:])
    return "".join(out)


def lua_leftovers(src):
    """Return (comment CJK tokens, string CJK tokens, other CJK tokens)."""
    comments, strings, other = [], [], []
    toks = scan_lua(src)
    last = 0
    for t in toks:
        if has_cjk(src[last:t.start]):
            other.append(src[last:t.start].strip())
        if has_cjk(t.text):
            if t.kind in ("comment", "lcomment"):
                comments.append(t)
            elif t.kind in ("string", "lstring"):
                strings.append(t)
            else:
                other.append(t.text)
        last = t.end
    if has_cjk(src[last:]):
        other.append(src[last:].strip())
    return comments, strings, other


# ----------------------------------------------------------- FX/XML lexers

def scan_fx(src):
    """Return (comment spans, string CJK snippets, other CJK snippets)."""
    comments, strings, other = [], [], []
    i, n = 0, len(src)
    while i < n:
        if src.startswith("//", i):
            k = src.find("\n", i)
            k = n if k == -1 else k
            comments.append((i, k))
            i = k
        elif src.startswith("/*", i):
            k = src.find("*/", i + 2)
            k = n if k == -1 else k + 2
            comments.append((i, k))
            i = k
        elif src[i] in ('"', "'"):
            q = src[i]
            j = i + 1
            while j < n:
                if src[j] == "\\":
                    j += 2
                elif src[j] == q:
                    j += 1
                    break
                else:
                    j += 1
            if has_cjk(src[i:j]):
                strings.append(src[i:j])
            i = j
        else:
            i += 1
    for a, b in comments:
        if has_cjk(src[a:b]):
            other.append(src[a:b])
    return comments, strings, other


def strip_fx_comments(src):
    comments, _, _ = scan_fx(src)
    out = []
    last = 0
    for a, b in comments:
        out.append(src[last:a])
        last = b
    out.append(src[last:])
    return "".join(out)


XML_COMMENT_RE = re.compile(r"<!--.*?-->", re.S)


def strip_xml_comments(src):
    return XML_COMMENT_RE.sub("", src)


# ------------------------------------------------------------ Python lexer

def py_comments_and_rest(src):
    """Return (comment token list, lines outside comments containing CJK)."""
    comments = []
    comment_lines = set()
    try:
        toks = list(tokenize.generate_tokens(io.StringIO(src).readline))
    except (tokenize.TokenError, IndentationError, SyntaxError) as exc:
        raise ValueError(str(exc))
    for tok in toks:
        if tok.type == tokenize.COMMENT:
            comments.append(tok)
            a = tok.start[0]
            b = tok.end[0] if tok.end[1] > 0 else tok.end[0]
            for ln in range(a, b + 1):
                comment_lines.add(ln)
    return comments, comment_lines


def py_cjk_comment_tokens(src):
    comments, _ = py_comments_and_rest(src)
    return [t for t in comments if has_cjk(t.string)]


def py_strings_with_cjk(src):
    """Return string snippets with CJK (comments excluded)."""
    result = []
    try:
        toks = list(tokenize.generate_tokens(io.StringIO(src).readline))
    except (tokenize.TokenError, IndentationError, SyntaxError):
        return result
    for tok in toks:
        if tok.type == tokenize.COMMENT:
            continue
        if has_cjk(tok.string):
            result.append((tok.start[0], tok.string))
    return result


# ----------------------------------------------------------------- helpers

def git_show(ref, path):
    proc = subprocess.run(["git", "show", f"{ref}:{path}"],
                          capture_output=True)
    if proc.returncode != 0:
        return None
    return proc.stdout.decode("utf-8")


def git_ls(ref):
    proc = subprocess.run(
        ["git", "ls-tree", "-r", "--name-only", ref],
        capture_output=True, text=True)
    if proc.returncode != 0:
        raise SystemExit(f"git ls-tree failed: {proc.stderr.strip()}")
    return proc.stdout.splitlines()


def in_scope(path):
    if path in ROOT_FILES:
        return True
    if any(path.startswith(d + "/") for d in SKIP_DIRS):
        return False
    if not path.endswith(EXTS):
        return False
    return any(path.startswith(d + "/") for d in SCOPE_DIRS)


def current_files():
    files = []
    for d in SCOPE_DIRS:
        for root, dirs, names in os.walk(d):
            rel_root = root.replace(os.sep, "/")
            if any(rel_root == s or rel_root.startswith(s + "/")
                   for s in SKIP_DIRS):
                continue
            dirs[:] = [x for x in dirs
                       if not any((rel_root + "/" + x) == s
                                  for s in SKIP_DIRS)]
            for name in names:
                path = os.path.join(root, name).replace(os.sep, "/")
                if in_scope(path):
                    files.append(path)
    for path in ROOT_FILES:
        if os.path.isfile(path):
            files.append(path)
    return sorted(set(files))


def read_text(path):
    with open(path, "rb") as f:
        return f.read().decode("utf-8")


def compile_lua(pairs, ref):
    """Compile base/current Lua sources with luac5.1 in one container."""
    tmp = tempfile.mkdtemp(prefix="dgs4-comments-")
    try:
        os.makedirs(os.path.join(tmp, "base"))
        os.makedirs(os.path.join(tmp, "cur"))
        os.makedirs(os.path.join(tmp, "out"))
        lines = ["#!/bin/sh", "cd /w"]
        for idx, (path, base_src, cur_src) in enumerate(pairs):
            with open(os.path.join(tmp, "base", f"{idx}.lua"), "w",
                      encoding="utf-8", newline="") as f:
                f.write(base_src)
            with open(os.path.join(tmp, "cur", f"{idx}.lua"), "w",
                      encoding="utf-8", newline="") as f:
                f.write(cur_src)
            lines.append(
                f"luac5.1 -s -o out/b_{idx}.luac base/{idx}.lua "
                f"|| echo 'COMPILE_FAIL base {idx}'")
            lines.append(
                f"luac5.1 -s -o out/c_{idx}.luac cur/{idx}.lua "
                f"|| echo 'COMPILE_FAIL cur {idx}'")
        with open(os.path.join(tmp, "compile.sh"), "w",
                  encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
        proc = subprocess.run(
            ["docker", "run", "--rm", "--network", "none",
             "-v", f"{tmp}:/w", "-w", "/w", "lfd-luac:local",
             "sh", "/w/compile.sh"],
            capture_output=True, text=True, timeout=300)
        failed = []
        for line in proc.stdout.splitlines():
            if line.startswith("COMPILE_FAIL"):
                failed.append(line)
        if proc.returncode != 0:
            failed.append(f"docker failed: {proc.stderr.strip()}")
        for idx, (path, _, _) in enumerate(pairs):
            if any(f" {idx}" == line.split()[-1]
                   for line in failed if line.startswith("COMPILE_FAIL")):
                continue
            bp = os.path.join(tmp, "out", f"b_{idx}.luac")
            cp = os.path.join(tmp, "out", f"c_{idx}.luac")
            if not (os.path.exists(bp) and os.path.exists(cp)):
                failed.append(f"missing bytecode for {path}")
                continue
            with open(bp, "rb") as f:
                b = f.read()
            with open(cp, "rb") as f:
                c = f.read()
            if b != c:
                failed.append(f"bytecode differs: {path}")
        return failed
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--base", default="lfd", help="git ref of the base branch")
    ap.add_argument("--no-compile", action="store_true",
                    help="skip the Lua bytecode comparison")
    ap.add_argument("--skip-chinese", action="store_true",
                    help="do not scan for remaining Chinese (mid-migration)")
    args = ap.parse_args()

    if not os.path.isdir(".git") and not os.path.isfile(".git"):
        raise SystemExit("run this from the dgs4 worktree root")

    base_files = {p for p in git_ls(args.base)
                  if in_scope(p) and p not in NEW_FILES}
    cur_files = {p for p in current_files() if p not in NEW_FILES}
    errors = []

    missing = sorted(base_files - cur_files)
    extra = sorted(cur_files - base_files)
    for p in missing:
        errors.append(f"missing in working tree: {p}")
    for p in extra:
        errors.append(f"extra file in scope: {p}")

    common = sorted(base_files & cur_files)
    lua_pairs = []
    fx_checked = xml_checked = py_checked = 0

    for path in common:
        base_src = git_show(args.base, path)
        if base_src is None:
            errors.append(f"cannot read base version: {path}")
            continue
        cur_src = read_text(path)
        ext = os.path.splitext(path)[1]
        if ext == ".lua":
            lua_pairs.append((path, base_src, cur_src))
            if strip_lua_comments(base_src) != strip_lua_comments(cur_src):
                errors.append(f"non-comment text differs: {path}")
            if sorted(ANNOT_RE.findall(base_src)) != \
                    sorted(ANNOT_RE.findall(cur_src)):
                errors.append(f"@annotations changed: {path}")
            if sorted(NUMBER_RE.findall(base_src)) != \
                    sorted(NUMBER_RE.findall(cur_src)):
                errors.append(f"numbers changed: {path}")
            if base_src.lower().count("dgs3") != cur_src.lower().count("dgs3"):
                errors.append(f"dgs3 references changed: {path}")
        elif ext == ".fx":
            fx_checked += 1
            if strip_fx_comments(base_src) != strip_fx_comments(cur_src):
                errors.append(f"non-comment text differs: {path}")
        elif ext == ".xml":
            xml_checked += 1
            if strip_xml_comments(base_src) != strip_xml_comments(cur_src):
                errors.append(f"non-comment text differs: {path}")
        elif ext == ".py":
            py_checked += 1
            try:
                a = ast.dump(ast.parse(base_src))
                b = ast.dump(ast.parse(cur_src))
            except SyntaxError as exc:
                errors.append(f"python syntax error in {path}: {exc}")
                continue
            if a != b:
                errors.append(f"AST differs: {path}")

    if not args.no_compile:
        errors.extend(compile_lua(lua_pairs, args.base))

    if args.skip_chinese:
        print(f"Lua files compared: {len(lua_pairs)} "
              f"(bytecode {'skipped' if args.no_compile else 'checked'})")
        print(f"FX files compared: {fx_checked}")
        print(f"XML files compared: {xml_checked}")
        print(f"Python files compared: {py_checked}")
        if errors:
            print(f"\n{len(errors)} ERROR(S):")
            for item in errors:
                print(f"  {item}")
        else:
            print("\nComparison checks passed.")
        return 1 if errors else 0

    # Scan the current tree for remaining Chinese.
    scanned = current_files() + ([p for p in NEW_FILES if os.path.isfile(p)])
    scanned = sorted(set(scanned))
    pending = sorted(p for p in scanned if p in PENDING)
    checked = [p for p in scanned if p not in PENDING]
    cn_comments = []
    cn_strings = []
    for path in checked:
        src = read_text(path)
        ext = os.path.splitext(path)[1]
        if ext == ".lua":
            c, s, other = lua_leftovers(src)
            for t in c:
                cn_comments.append(f"{path}:{line_of(src, t.start)}: "
                                   f"{t.text.strip()[:160]}")
            for t in s:
                cn_strings.append(f"{path}:{line_of(src, t.start)}: "
                                  f"{t.text.strip()[:160]}")
            for text in other:
                cn_comments.append(f"{path}: unexpected Chinese outside "
                                   f"comment/string: {text[:160]}")
        elif ext == ".fx":
            comments, strings, other = scan_fx(src)
            for text in other:
                cn_comments.append(f"{path}: Chinese in comment: "
                                   f"{text.strip()[:160]}")
            for text in strings:
                cn_strings.append(f"{path}: Chinese in string: "
                                  f"{text.strip()[:160]}")
        elif ext == ".xml":
            for cmt in XML_COMMENT_RE.findall(src):
                if has_cjk(cmt):
                    cn_comments.append(
                        f"{path}:{line_of(src, src.find(cmt))}: "
                        f"Chinese in comment: {cmt.strip()[:160]}")
            rest = strip_xml_comments(src)
            for ln, line in enumerate(rest.splitlines(), 1):
                if has_cjk(line):
                    cn_strings.append(f"{path}:{ln}: {line.strip()[:160]}")
        elif ext == ".py":
            for t in py_cjk_comment_tokens(src):
                cn_comments.append(
                    f"{path}:{t.start[0]}: {t.string.strip()[:160]}")
            for ln, text in py_strings_with_cjk(src):
                cn_strings.append(f"{path}:{ln}: {text.strip()[:160]}")

    for item in cn_comments:
        errors.append(f"Chinese comment remains: {item}")

    print(f"Lua files compared: {len(lua_pairs)} "
          f"(bytecode {'skipped' if args.no_compile else 'checked'})")
    print(f"FX files compared: {fx_checked}")
    print(f"XML files compared: {xml_checked}")
    print(f"Python files compared: {py_checked}")
    if pending:
        print(f"Pending (not translated yet, skipped in scan): "
              f"{', '.join(pending)}")
    if errors:
        print(f"\n{len(errors)} ERROR(S):")
        for item in errors:
            print(f"  {item}")
    else:
        print("\nAll checks passed.")
    print(f"\nRemaining Chinese outside comments: {len(cn_strings)}")
    for item in cn_strings:
        print(f"  {item}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
