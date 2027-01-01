import csv, sys, statistics as s
for path in sys.argv[1:]:
    rows = [{k: float(v) for k, v in r.items()} for r in csv.DictReader(open(path))]
    w = sorted(r["wall"] for r in rows)
    pct = lambda p: w[int(p * (len(w) - 1))]
    secs = sum(w) / 1000
    print(f"\n{path.split('/')[-2]}: {len(rows)} frames, {len(rows)/secs:.0f} fps avg | ms mean {s.mean(w):.2f} p50 {pct(.5):.2f} p95 {pct(.95):.2f} p99 {pct(.99):.2f} max {w[-1]:.1f}"
          f" | >16.7ms {sum(x>16.7 for x in w)} >33ms {sum(x>33 for x in w)}")
    keys = ["script", "draw", "rcpu", "rgpu", "phys", "ticks", "draws", "prims", "pending", "pipelines"]
    slow = [r for r in rows if r["wall"] > 16.7]
    for name, set_ in (("all", rows), ("slow", slow)):
        if set_:
            print(f"  {name:5}" + " ".join(f"{k}={s.mean(r[k] for r in set_):.4g}" for k in keys))
    if "moved" in rows[0]:
        print(f"  frames where the camera did not move: {100 * sum(r['moved'] < 1e-3 for r in rows) / len(rows):.0f}%")
