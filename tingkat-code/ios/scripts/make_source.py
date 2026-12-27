"""Writes apps.json, the SideStore source that points at the newest build.

Usage: make_source.py <ipa> <version> <build> <tag> <out>
Reads GITHUB_REPOSITORY (owner/repo) from the environment.
"""

import json
import os
import sys
from datetime import datetime, timezone

ipa, version, build, tag, out = sys.argv[1:6]
repo = os.environ["GITHUB_REPOSITORY"]
owner = repo.split("/")[0]
download = f"https://github.com/{repo}/releases/download/{tag}/Tingkat.ipa"
size = os.path.getsize(ipa)
date = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

source = {
    "name": "Tingkat",
    "identifier": f"io.github.{owner.lower()}.caltrack.source",
    "sourceURL": f"https://github.com/{repo}/releases/latest/download/apps.json",
    "apps": [
        {
            "name": "Tingkat",
            "bundleIdentifier": f"io.github.{owner.lower()}.caltrack",
            "developerName": owner,
            "subtitle": "Calorie and macro diary for Singapore food.",
            "localizedDescription": "A private calorie and macro diary with hawker dishes, restaurants and packaged foods.",
            "iconURL": f"https://raw.githubusercontent.com/{repo}/main/tingkat-code/ios/Caltrack/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png",
            "tintColor": "#2F6B34",
            # Older versions of SideStore read these top-level fields.
            "version": version,
            "versionDate": date,
            "downloadURL": download,
            "size": size,
            "versions": [
                {
                    "version": version,
                    "buildVersion": build,
                    "date": date,
                    "downloadURL": download,
                    "size": size,
                    "minOSVersion": "27.0",
                    "localizedDescription": f"Build {build}",
                }
            ],
            "appPermissions": {"entitlements": [], "privacy": {}},
        }
    ],
    "news": [],
}

with open(out, "w") as f:
    json.dump(source, f, indent=2)
print(f"Wrote {out} for {version} ({build}), {size} bytes")
