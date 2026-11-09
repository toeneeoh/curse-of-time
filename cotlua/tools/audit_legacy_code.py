"""Inventory surviving old lines in manifest-loaded, first-party runtime code.

Git blame is evidence of surviving line history, not a complete provenance audit:
rewrites and copied code can obscure older origins. This command changes no source.
"""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cutoff", default="2025-01-01", help="Count lines authored before this UTC date")
    parser.add_argument("--limit", type=int, default=30)
    parser.add_argument("--json", type=Path, help="Optional report path inside the repository")
    args = parser.parse_args()
    cutoff = datetime.strptime(args.cutoff, "%Y-%m-%d").replace(tzinfo=timezone.utc).timestamp()
    repo = Path(__file__).resolve().parents[2]
    source = repo / "cotlua" / "src"
    manifest = (source / "bootstrap" / "root.lua").read_text(encoding="utf-8-sig")
    entries = re.findall(r"dofile\(['\"]([^'\"]+)['\"]\)", manifest)
    rows = []
    for entry in entries:
        if entry.startswith(("vendor/", "devtools/", "config/", "bootstrap/")):
            continue
        path = (source / entry).relative_to(repo).as_posix()
        result = subprocess.run(["git", "blame", "--line-porcelain", "--", path], cwd=repo,
                                capture_output=True, encoding="utf-8", errors="replace", check=True)
        times = [int(value) for value in re.findall(r"^author-time (\d+)$", result.stdout, re.M)]
        if not times:
            continue
        rows.append({"path": path, "lines": len(times), "old_lines": sum(t < cutoff for t in times),
                     "oldest": datetime.fromtimestamp(min(times), timezone.utc).strftime("%Y-%m-%d")})
    rows.sort(key=lambda row: (-row["old_lines"], row["path"]))
    for row in rows[:max(0, args.limit)]:
        print(f'{row["old_lines"]:4} old / {row["lines"]:4} lines; oldest {row["oldest"]}; {row["path"]}')
    print(f'{len(rows)} active runtime files; {sum(r["old_lines"] for r in rows)} surviving lines before {args.cutoff}')
    if args.json:
        output = (repo / args.json).resolve()
        if not output.is_relative_to(repo):
            parser.error("Report output must remain inside the repository")
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(json.dumps({"cutoff": args.cutoff, "files": rows}, indent=2) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
