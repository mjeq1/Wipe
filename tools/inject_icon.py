import plistlib, subprocess, os, sys

src, app = sys.argv[1], sys.argv[2]
sizes = {
    "Icon.png": 57, "Icon@2x.png": 114, "Icon@3x.png": 171,
    "Icon-20.png": 20, "Icon-20@2x.png": 40, "Icon-20@3x.png": 60,
    "Icon-29.png": 29, "Icon-29@2x.png": 58, "Icon-29@3x.png": 87,
    "Icon-40.png": 40, "Icon-40@2x.png": 80, "Icon-40@3x.png": 120,
    "Icon-60.png": 60, "Icon-60@2x.png": 120, "Icon-60@3x.png": 180,
    "Icon-76.png": 76, "Icon-76@2x.png": 152, "Icon-83.5@2x.png": 167,
}
for name, size in sizes.items():
    subprocess.run(["sips", "-z", str(size), str(size), src, "--out", os.path.join(app, name)], check=True, stdout=subprocess.DEVNULL)
names = [n[:-4] for n in sizes]
plist = os.path.join(app, "Info.plist")
with open(plist, "rb") as f:
    d = plistlib.load(f)
d["CFBundleIconFile"] = "Icon"
d["CFBundleIconFiles"] = names
d["CFBundleIcons"] = {"CFBundlePrimaryIcon": {"CFBundleIconFiles": names, "UIPrerenderedIcon": False}}
d["CFBundleIcons~ipad"] = {"CFBundlePrimaryIcon": {"CFBundleIconFiles": names, "UIPrerenderedIcon": False}}
with open(plist, "wb") as f:
    plistlib.dump(d, f)
print("icon injected")
