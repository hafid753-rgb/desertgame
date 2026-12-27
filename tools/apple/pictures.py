#!/usr/bin/env python3
"""pictures.py LOG FOLDER   the pictures that played.gd wrote into a log as text, as files again"""
import base64, os, re, sys

got, name_of_run = {}, "run"
for line in open(sys.argv[1], errors="replace"):
    m = re.search(r"pictures of (\w+)", line)
    if m:
        name_of_run = m[1]
    m = re.search(r"PICTURE (\w+) (\d+) ([A-Za-z0-9+/=]+)", line)
    if m:
        got.setdefault((name_of_run, m[1]), {})[int(m[2])] = m[3]
os.makedirs(sys.argv[2], exist_ok=True)
for (run, name), parts in got.items():
    path = os.path.join(sys.argv[2], f"{run}__{name}.jpg")
    with open(path, "wb") as f:
        f.write(base64.b64decode("".join(parts[k] for k in sorted(parts))))
    print(path, os.path.getsize(path))
