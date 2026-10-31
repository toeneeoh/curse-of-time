"""Run persistence checks with verified Warcraft and desktop number layouts.

Requires an official Lua 5.3 interpreter compiled with -DLUA_32BITS and a
desktop Lua executable (LuaLS's script runner is also supported).
"""
import argparse
from pathlib import Path
import subprocess
import sys

SUITES = (
    "test_save_words", "test_save_format", "test_character_saves",
    "test_profile_record", "test_profile_flow", "test_save_storage",
    "test_save_startup", "test_save_reconstruction", "test_inventory_loadout",
    "test_stat_allocation", "test_file_io", "test_save_journal",
)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lua32", required=True, type=Path)
    parser.add_argument("--lua64", required=True, type=Path)
    parser.add_argument("--all", action="store_true", help="Run every standalone Lua regression, including gameplay systems")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    suites = tuple(path.stem for path in sorted((root / "cotlua" / "tools").glob("test_*.lua"))) if args.all else SUITES
    output = root / "output" / ("gameplay-number-runtimes" if args.all else "persistence-number-runtimes")
    output.mkdir(parents=True, exist_ok=True)
    failed = []
    for label, executable, maximum, float_size in (
        ("warcraft32", args.lua32.resolve(), "0x7FFFFFFF", 4),
        ("desktop64", args.lua64.resolve(), "0x7FFFFFFFFFFFFFFF", 8),
    ):
        probe = output / (label + "_probe.lua")
        probe.write_text(
            f"assert(math.maxinteger == {maximum}, 'Wrong integer width')\n"
            f"assert(string.packsize('n') == {float_size}, 'Wrong float width')\n"
            "print('PASS: interpreter number layout')\n",
            encoding="utf-8",
        )
        for name, script in (("probe", probe), *((name, root / "cotlua" / "tools" / (name + ".lua")) for name in suites)):
            result = subprocess.run([str(executable), str(script)], cwd=root, text=True, capture_output=True)
            log = result.stdout + result.stderr
            (output / f"{label}_{name}.log").write_text(log, encoding="utf-8")
            ok = result.returncode == 0 and "stack traceback:" not in log and "assertion failed!" not in log
            print(f"{'PASS' if ok else 'FAIL'} {label}: {name}")
            if not ok:
                failed.append((label, name))
                print(log)
                if name == "probe":
                    break
    if failed:
        return 1
    print(f"PASS: {len(suites)} {'regression' if args.all else 'persistence'} suites on both number layouts")
    return 0


if __name__ == "__main__":
    sys.exit(main())
