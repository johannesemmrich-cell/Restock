#!/usr/bin/env python3
"""Issue #358: belegt am fertigen .xcarchive, dass App und alle Erweiterungen mit dem iOS-27-SDK (oder neuer)
gebaut sind und die Mindestversion iOS 18.0 bleibt (ITMS-90725).

Aufruf: python3 -I scripts/check_archive_sdk.py <Pfad.xcarchive>; Tabelle nach $GITHUB_STEP_SUMMARY, Abweichung = Exit 1."""
import os
import plistlib
import re
import sys
from pathlib import Path

MIN_SDK_MAJOR = 27
MINIMUM_OS = "18.0"
REQUIRED_EXTENSIONS = ("SmartCartWidgets.appex", "RestockShareExtension.appex")


def read_info(bundle):
    """Info.plist des Pakets; leer, wenn sie fehlt oder unlesbar ist (dann gelten alle Schlüssel als fehlend)."""
    try:
        info = plistlib.loads((bundle / "Info.plist").read_bytes())
    except Exception:  # plistlib wirft je nach Schaden verschiedene Fehlerarten
        return {}
    return info if isinstance(info, dict) else {}


def check_bundle(bundle):
    """Liefert (Tabellenzeile, Liste der Abweichungen) für ein Paket."""
    info = read_info(bundle)
    sdk, minimum = info.get("DTSDKName", "fehlt"), info.get("MinimumOSVersion", "fehlt")
    problems = []
    major = re.match(r"iphoneos([0-9]+)", sdk) if isinstance(sdk, str) else None
    if not major or int(major.group(1)) < MIN_SDK_MAJOR:
        problems.append(f"DTSDKName {sdk!r}, erwartet iphoneos{MIN_SDK_MAJOR} oder neuer")
    if minimum != MINIMUM_OS:
        problems.append(f"MinimumOSVersion {minimum!r}, erwartet {MINIMUM_OS}")
    return (bundle.name, sdk, minimum, "ABWEICHUNG" if problems else "OK"), problems


def check_archive(archive):
    """Liefert (Tabellenzeilen, Fehlermeldungen) für App und Erweiterungen des Archivs."""
    folder = Path(archive) / "Products/Applications"
    apps = sorted(folder.glob("*.app"))
    if not apps:
        return [], [f"keine App unter {folder}"]
    extensions = sorted(folder.glob("*.app/PlugIns/*.appex"))
    rows, errors = [], []
    for bundle in apps + extensions:
        row, problems = check_bundle(bundle)
        rows.append(row)
        if problems:
            errors.append(f"{bundle.name}: {'; '.join(problems)}")
    for name in REQUIRED_EXTENSIONS:
        if name not in {e.name for e in extensions}:
            rows.append((name, "fehlt", "fehlt", "ABWEICHUNG"))
            errors.append(f"{name}: Erweiterung fehlt im Archiv")
    return rows, errors


def main(argv):
    if len(argv) != 2:
        print("Aufruf: check_archive_sdk.py <Pfad.xcarchive>", file=sys.stderr)
        return 2
    rows, errors = check_archive(argv[1])
    lines = ["| Paket | SDK | Mindestversion | Ergebnis |", "|---|---|---|---|"]
    lines += ["| " + " | ".join(str(cell) for cell in row) + " |" for row in rows]
    table = "\n".join(lines) + "\n"
    print(table)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(table)
    for error in errors:
        print(f"::error::SDK-Prüfung am Archiv: {error}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
