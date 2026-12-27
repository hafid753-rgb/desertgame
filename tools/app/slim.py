# slim.py FOLDER   takes out of an exported iPhone project what only Apple's simulator would use (more than half of it)
import plistlib, shutil, sys
from pathlib import Path

gone = 0
for f in sorted(Path(sys.argv[1]).rglob("*.xcframework/Info.plist")):
    p = plistlib.loads(f.read_bytes())
    keep = [l for l in p["AvailableLibraries"] if l.get("SupportedPlatformVariant") != "simulator"]
    for l in p["AvailableLibraries"]:
        d = f.parent / l["LibraryIdentifier"]
        if l not in keep and d.is_dir():
            gone += sum(q.stat().st_size for q in d.rglob("*") if q.is_file())
            shutil.rmtree(d)
    if keep:
        p["AvailableLibraries"] = keep
        f.write_bytes(plistlib.dumps(p))
print("slim: %d MB less" % (gone / 1e6))
