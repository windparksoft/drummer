#!/usr/bin/env python3

import os
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

HIER = os.path.dirname(os.path.abspath(__file__))
NS = "{urn:oasis:names:tc:xliff:document:1.2}"


def main():
    if not os.path.exists(os.path.join(HIER, "drummer.xcodeproj")):
        subprocess.run(["xcodegen", "generate", "--quiet", "--spec", "project.yml"], cwd=HIER, check=True)
    with tempfile.TemporaryDirectory() as tmp:
        r = subprocess.run(["xcodebuild", "-exportLocalizations", "-project", "drummer.xcodeproj",
                            "-localizationPath", tmp, "-exportLanguage", "en"],
                           cwd=HIER, capture_output=True, text=True)
        xliff = os.path.join(tmp, "en.xcloc", "Localized Contents", "en.xliff")
        if r.returncode != 0 or not os.path.exists(xliff):
            sys.exit("xcodebuild -exportLocalizations ging nicht:\n" + r.stdout[-2000:] + r.stderr[-2000:])
        luecken, gesamt = [], 0
        for datei in ET.parse(xliff).getroot().iter(NS + "file"):
            for u in datei.iter(NS + "trans-unit"):
                gesamt += 1
                ziel = u.find(NS + "target")
                quelle = u.find(NS + "source").text or ""
                if quelle and (ziel is None or not (ziel.text or "").strip()):
                    luecken.append("%s: %s" % (os.path.basename(datei.get("original")), u.get("id")))
    print("%d Texte, %d ohne Englisch" % (gesamt, len(luecken)))
    for l in luecken:
        print("  " + l)
    return 1 if luecken else 0


if __name__ == "__main__":
    sys.exit(main())
