import glob, plistlib, json, os, subprocess

dirs = [
    os.path.expanduser("~/Library/Developer/Xcode/UserData/Provisioning Profiles"),
    os.path.expanduser("~/Library/MobileDevice/Provisioning Profiles"),
]
for d in dirs:
    print("Scanning:", d)
    files = sorted(glob.glob(os.path.join(d, "*.mobileprovision")))
    for f in files:
        print("=== file:", os.path.basename(f))
        try:
            xml = subprocess.run(["security", "cms", "-D", "-i", f], capture_output=True, check=True).stdout
            p = plistlib.loads(xml)
        except Exception as e:
            print("decode/parse failed:", e)
            continue
        ent = p.get("Entitlements", {}) or {}
        print("Name:", p.get("Name"))
        print("Entitlements:")
        print(json.dumps(ent, indent=2, sort_keys=True))
        groups = ent.get("com.apple.security.application-groups")
        print("HAS_APP_GROUPS:", bool(groups), groups)
