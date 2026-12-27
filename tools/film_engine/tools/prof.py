"""prof.py LOG [how many [first]]: the engine's own script profiler (-d --profiling), all its samples of one run averaged: which functions take how long (ms a picture)"""
import sys, re, collections
own = collections.Counter(); all_ = collections.Counter(); calls = collections.Counter(); n = 0; first = int(sys.argv[3]) if len(sys.argv) > 3 else 0
name = None; seen = -1
for l in open(sys.argv[1], errors="replace"):
    if l.startswith("FRAME:"): seen += 1; n += seen >= first; continue
    m = re.match(r"\d+:(.*)", l)
    if m: name = m.group(1).strip(); continue
    m = re.search(r"total: ([\d.e-]+)/.*self: ([\d.e-]+)/.*calls: (\d+)", l)
    if m and name and seen >= first: all_[name] += float(m.group(1)); own[name] += float(m.group(2)); calls[name] += int(m.group(3))
k = int(sys.argv[2]) if len(sys.argv) > 2 else 30
print(n, "samples; own time | with what it calls | calls")
for f, t in own.most_common(k): print("%7.2f %7.2f %6.0f  %s" % (t * 1000 / n, all_[f] * 1000 / n, calls[f] / n, f.replace("res://game/", "")))
print("--- by total"); 
for f, t in all_.most_common(k): print("%7.2f %7.2f %6.0f  %s" % (own[f] * 1000 / n, t * 1000 / n, calls[f] / n, f.replace("res://game/", "")))
