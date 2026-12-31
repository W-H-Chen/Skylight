#!/usr/bin/env python3
"""Offline checks against the actual signed artifact, including the retained update identity."""
import hashlib
import os
from pathlib import Path
import re
import subprocess
import sys
from zipfile import ZipFile, ZIP_STORED

ROOT = Path(__file__).resolve().parents[1]
SDK = Path(os.getenv("ANDROID_HOME", str(Path.home() / "Library/Android/sdk")))
TOOLS = Path(os.getenv("AIR_BUILD_TOOLS", str(SDK / "build-tools/36.0.0")))
APK = Path(sys.argv[1]) if len(sys.argv)>1 else ROOT / "dist/Skylight-Air-v1.0.1-Android.apk"
CERT = "4cfb703fb2cbe1c10d580069008af3f29dd70409b405ad5ca4c132aebe49423c"

def check(ok, message):
    if not ok:
        raise SystemExit("FAIL: "+message)

def run(*args):
    return subprocess.check_output([str(a) for a in args], text=True)

sign = run("java", "-jar", TOOLS/"lib/apksigner.jar", "verify", "--verbose", "--print-certs", APK)
check("certificate SHA-256 digest: "+CERT in sign and "Number of signers: 1" in sign, "update signer")
for version in [2,3]:
    check(f"Verified using v{version} scheme (APK Signature Scheme v{version}): true" in sign,
          f"APK signature v{version}")
run(TOOLS/"zipalign", "-c", "-p", "4", APK)
aapt = TOOLS/"aapt2"
badge = run(aapt, "dump", "badging", APK)
permissions = re.findall(r"uses-permission: name='android.permission.([^']+)'", badge)
check(sorted(permissions) == ["ACCESS_NETWORK_STATE","INTERNET","RECEIVE_BOOT_COMPLETED"], "permissions")
for required in ["package: name='com.skyline.daikinair'","application-label:'Skylight · 空气'",
                 "application-label-en:'Skylight Air'","minSdkVersion:'26'","targetSdkVersion:'36'",
                 "launchable-activity: name='com.skyline.daikinair.AirActivity'", "provides-component:'app-widget'"]:
    check(required in badge, required)
manifest=run(aapt,"dump","xmltree",APK,"--file","AndroidManifest.xml")
check(not re.search(r"debuggable\(.*\)=true",manifest), "debuggable")
check(re.search(r"allowBackup\(.*\)=false",manifest), "backup")
check("android.permission.BIND_JOB_SERVICE" in manifest, "job service binding")
for cls in ['AirActivity','AirWidget','PollJob']:
    check(('=".'+cls+'"') in manifest or ('="com.skyline.daikinair.'+cls+'"') in manifest, cls+' registration')
with ZipFile(APK) as package:
    check(package.testzip() is None, "ZIP integrity")
    check(package.getinfo("resources.arsc").compress_type==ZIP_STORED,"resources.arsc compression")
    check(set(name for name in package.namelist() if name.startswith("assets/"))==
          {"assets/air.js","assets/air.css","assets/index.html"}, "WebView files")
    page=package.read("assets/index.html")
    check(b"Content-Security-Policy" in page and b"default-src 'none'" in page and
          b"'unsafe-eval'" not in page and b"'unsafe-inline'" not in page, "CSP")
    for name in package.namelist():
        check(not re.search(r"\.(?:p12|p7b|keystore|jks|db|sqlite|pem|log|map|java|ts|jar)$",name,re.I), "unexpected file")
        data=package.read(name)
        for term in [str(Path.home()).encode(),b'/private/tmp/',b'not-a-real-secret',b'fixture.js',b'BEGIN PRIVATE KEY',
                     b'identity.password',b'aabbcc0000',b'NativeCallsTest',b'android-json-0.',b'sqlite-jdbc',b'org/sqlite/JDBC']:
            check(term not in data,"private or test content in "+name)
    js=package.read('assets/air.js')
    check(b'Skyline' not in js and "Skylight · 空气".encode() in js,"display name")
    check(set(re.findall(rb'wss://[A-Za-z0-9./]+',js))=={b'wss://mqtt.fjrcn.com/mqtt',b'wss://mqtt.fjrcn.cn/mqtt'},'broker list')
    check(set(re.findall(rb'192\.168\.[0-9]+\.[0-9]+',js)) <= {b'192.168.1.20'}, "unexpected private example")
    dex=package.read("classes.dex")
    for cls in ["AirActivity","NativeCalls","PollJob","AirWidget","WidgetState","AirStore","Sensor","Lan","Sqlite"]:
        check(("Lcom/skyline/daikinair/"+cls+";").encode() in dex,"missing "+cls)
print("PASS | signer, alignment, manifest, widget, classes, asset allowlist and privacy checks")
print(APK.name, APK.stat().st_size, "bytes", hashlib.sha256(APK.read_bytes()).hexdigest())
