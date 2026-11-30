#!/usr/bin/env python3
"""scan-secrets.py: refuse to commit a token, key or password.

Looks at the files it is given (or every tracked file with --staged) and exits 1 when something
looks like a credential. This is a safety net for a public repo, not a replacement for the
exclude list in lib/excludes.txt.

  scan-secrets.py --staged        the files git is about to commit
  scan-secrets.py FILE...         just these
"""
import os
import re
import subprocess
import sys

# (name, regex). Deliberately narrow: a false positive is a few seconds, a leaked key is not.
RULES = [
    ("GitHub token",        re.compile(r"\bgh[pousr]_[A-Za-z0-9]{20,}")),
    ("GitHub fine token",   re.compile(r"\bgithub_pat_[A-Za-z0-9_]{20,}")),
    ("OpenAI-style key",    re.compile(r"\bsk-[A-Za-z0-9_-]{20,}")),
    ("Anthropic key",       re.compile(r"\bsk-ant-[A-Za-z0-9_-]{20,}")),
    ("AWS access key",      re.compile(r"\bAKIA[0-9A-Z]{16}\b")),
    ("Google API key",      re.compile(r"\bAIza[0-9A-Za-z_-]{30,}")),
    ("Slack token",         re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}")),
    ("Stripe key",          re.compile(r"\b(sk|rk)_live_[A-Za-z0-9]{20,}")),
    ("Private key block",   re.compile(r"-----BEGIN (RSA|OPENSSH|EC|DSA|PGP) PRIVATE KEY-----")),
    ("Discord bot token",   re.compile(r"\b[MN][A-Za-z\d]{23}\.[\w-]{6}\.[\w-]{27}")),
    ("generic assignment",  re.compile(r"(?i)\b(api[_-]?key|secret|password|passwd|token)\b\s*[:=]\s*[\"']([^\"'\s]{16,})[\"']")),
]

# the generic rule is noisy on real configs; these values are obviously placeholders
PLACEHOLDER = re.compile(
    r"(?i)^(x+|\*+|\.\.\.|changeme|your[-_]?\w+|placeholder|example|dummy|<.*>|\$\{.*\}|@\w+@|true|false|null|none|0+)$")

TEXTY = (".conf", ".json", ".jsonc", ".lua", ".sh", ".bash", ".zsh", ".fish", ".qml", ".js", ".ts",
         ".py", ".md", ".txt", ".ini", ".toml", ".yaml", ".yml", ".css", ".html", ".service",
         ".timer", ".desktop", ".vim", ".lua", ".diff")
MAX_BYTES = 2 * 1024 * 1024


def staged_files():
    out = subprocess.run(["git", "diff", "--cached", "--name-only", "--diff-filter=ACMR"],
                         capture_output=True, text=True).stdout
    return [f for f in out.splitlines() if f.strip()]


def looks_texty(path):
    if os.path.splitext(path)[1].lower() in TEXTY:
        return True
    name = os.path.basename(path)
    return not ("." in name and name.rsplit(".", 1)[1] not in ("bashrc", "gitconfig", "bash_profile"))


def scan(path):
    hits = []
    try:
        if os.path.getsize(path) > MAX_BYTES:
            return hits
        with open(path, "r", encoding="utf-8", errors="ignore") as fh:
            lines = fh.readlines()
    except OSError:
        return hits
    for n, line in enumerate(lines, 1):
        if len(line) > 4000:
            continue
        for name, rx in RULES:
            for m in rx.finditer(line):
                if name == "generic assignment" and PLACEHOLDER.match(m.group(2)):
                    continue
                hits.append((path, n, name))
                break
    return hits


def main():
    args = sys.argv[1:]
    if args == ["--staged"]:
        root = subprocess.run(["git", "rev-parse", "--show-toplevel"],
                              capture_output=True, text=True).stdout.strip() or "."
        files = [os.path.join(root, f) for f in staged_files()]
    else:
        files = args
    hits = []
    for f in files:
        if not os.path.exists(f) or not os.path.isfile(f):
            continue
        if not looks_texty(f) and args != ["--staged"]:
            continue
        hits += scan(f)
    if not hits:
        return 0
    print("\nRefusing to commit: these look like credentials.\n", file=sys.stderr)
    for path, n, name in hits[:60]:
        try:
            rel = os.path.relpath(path)
        except ValueError:
            rel = path
        print("  %-60s line %-5d %s" % (rel, n, name), file=sys.stderr)
    print("\nTake the value out (or add the file to lib/excludes.txt), then commit again.", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
