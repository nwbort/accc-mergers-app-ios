#!/usr/bin/env python3
"""Describe a built IPA for the AltStore source mergers.fyi serves.

    scripts/release_metadata.py IPA NOTES_FILE > altstore-version.json

Run by the release workflow on macOS, after the app is signed ad hoc. The site
(`scripts/generate/altstore_source.py` in nwbort/accc-mergers) reads this file
off each GitHub release and turns it into one entry of `versions` in
https://mergers.fyi/altstore.json, so the source never has to unzip an IPA.

AltStore refuses to install an app whose entitlements or privacy permissions
differ from what its source lists, so both are read from the IPA itself:
entitlements from the code signature of the app and every extension (less the
two AltStore says to leave out, which a real signature always carries), and
privacy permissions from every `NS…UsageDescription` in their Info.plists.
"""

import json
import os
import plistlib
import subprocess
import sys
import tempfile
import zipfile
from datetime import datetime, timezone
from pathlib import Path

# Always present on a signed app, so AltStore says not to list them.
IMPLICIT_ENTITLEMENTS = {"application-identifier", "com.apple.developer.team-identifier"}


def bundles(app: Path) -> list[Path]:
    """The app and every extension inside it."""
    return [app, *sorted(app.glob("PlugIns/*.appex"))]


def executable(bundle: Path) -> Path:
    info = plistlib.loads((bundle / "Info.plist").read_bytes())
    return bundle / info["CFBundleExecutable"]


def entitlements(binary: Path) -> dict:
    out = subprocess.run(
        ["codesign", "-d", "--entitlements", "-", "--xml", str(binary)],
        check=True, capture_output=True,
    ).stdout
    return plistlib.loads(out) if out.strip() else {}


def main(ipa_path: str, notes_path: str) -> None:
    ipa = Path(ipa_path)
    with tempfile.TemporaryDirectory() as tmp:
        with zipfile.ZipFile(ipa) as z:
            z.extractall(tmp)
        (app,) = Path(tmp, "Payload").glob("*.app")
        info = plistlib.loads((app / "Info.plist").read_bytes())

        ents: set[str] = set()
        privacy: dict[str, str] = {}
        for bundle in bundles(app):
            ents |= set(entitlements(executable(bundle)))
            bundle_info = plistlib.loads((bundle / "Info.plist").read_bytes())
            for key, value in bundle_info.items():
                if key.startswith("NS") and key.endswith("UsageDescription"):
                    privacy.setdefault(key, value)

    meta = {
        "bundleIdentifier": info["CFBundleIdentifier"],
        "version": info["CFBundleShortVersionString"],
        "buildVersion": info["CFBundleVersion"],
        "minOSVersion": info.get("MinimumOSVersion"),
        "date": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "size": ipa.stat().st_size,
        "localizedDescription": Path(notes_path).read_text().strip(),
        "commit": os.environ.get("GITHUB_SHA"),
        "appPermissions": {
            "entitlements": sorted(ents - IMPLICIT_ENTITLEMENTS),
            "privacy": dict(sorted(privacy.items())),
        },
    }
    json.dump(meta, sys.stdout, indent=2)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main(*sys.argv[1:])
