#!/usr/bin/env python3
"""Check the public, unsigned release build before sharing it. Never reads a signing key."""
import argparse
import hashlib
import json
from pathlib import Path
import struct
from zipfile import ZipFile


def check(condition, message):
    if not condition:
        raise SystemExit("FAIL: " + message)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("hap", type=Path)
    hap = parser.parse_args().hap
    root = Path(__file__).resolve().parents[1]
    app = json.loads((root / "AppScope/app.json5").read_text(encoding="utf-8"))["app"]
    expected = {
        "module.json", "resources.index", "pack.info", "pkgSdkInfo.json",
        "resources/base/profile/main_pages.json", "resources/base/profile/form_config.json",
        "resources/base/media/skylight.png", "ets/widget/component_collection.json",
        "ets/widgets.abc", "ets/modules.abc",
    }
    with ZipFile(hap) as package, hap.open("rb") as raw:
        # This single-module Hvigor build has no signing block between the last
        # compressed member and the central directory. Reject changes for review.
        entries = package.infolist()
        check(len(entries) == len(expected) and set(package.namelist()) == expected, "file list")
        last = max(entries, key=lambda item: item.header_offset)
        raw.seek(last.header_offset)
        name_len, extra_len = struct.unpack_from("<HH", raw.read(30), 26)
        end = last.header_offset + 30 + name_len + extra_len + last.compress_size
        check(end == package.start_dir, "signature or unexpected data before ZIP central directory")
        check(not package.comment and package.testzip() is None, "package integrity")
        module = json.loads(package.read("module.json"))
        identity, entry = module["app"], module["module"]
        for key in ("bundleName", "versionName", "versionCode"):
            check(identity[key] == app[key], key)
        check(identity["debug"] is False and identity["buildMode"] == "release", "release build")
        check(set(entry["deviceTypes"]) == {"phone", "tablet", "2in1"}, "device types")
        check(entry["abilities"][0]["orientation"] == "auto_rotation", "orientation")
        check([p["name"] for p in entry["requestPermissions"]] == ["ohos.permission.INTERNET"], "permissions")
        check({e["name"] for e in entry["extensionAbilities"]} == {"AirFormAbility", "AirWorkAbility"}, "extensions")
        resources = package.read("resources.index")
        for name in ("Skylight · 空气", "Skylight Air"):
            check(name.encode() in resources, "localized app name")
        for path in expected:
            data = package.read(path)
            for marker in (b"/Users/", b"/private/tmp/", b"sign-config.json5", b"BEGIN PRIVATE KEY",
                           b"BEGIN CERTIFICATE", b"Skyline", b".p7b", b".p12"):
                check(marker not in data, "unexpected local or signing data in " + path)
    print("PASS | unsigned release, manifest, resources, file list and privacy checks")
    print(hap.name, hap.stat().st_size, "bytes", hashlib.sha256(hap.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
