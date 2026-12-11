#!/usr/bin/env python3
"""Draws results as SVG.

    ./plot bars results.jsonl > bars.svg
    ./plot chips results.jsonl --workload linux > chips.svg
    ./plot runs results.jsonl > runs.svg
    ./plot cores results.jsonl --workload linux > cores.svg
    ./plot time results.jsonl --workload disk --of written_mb > time.svg
    ./plot race results.jsonl --workload disk --of written_mb > race.svg
    ./plot report results.jsonl > report.html

    --group "Amazon=github:6975P:4"

bars shows the middle run, chips the middle run on each chip, runs a dot for every run, cores how the time falls with more cores, and time
what the machine did each second. race adds that up until the work is done,
speed gives what it did in a second, and busy how hard it worked. report is
a page with all of these. A group is a name, then the where, a part of the
cpu and the cores that runs must have. The last two are optional, and the last
group that fits a run takes it. Without groups there is one for each where.
"""
import argparse
import json
import math
import statistics
from html import escape as esc

COLORS = ["#0fbf3e", "#8cf2a6", "#df7d52", "#f1e7d4"]
SAMPLE = ["second", "busy", "waiting", "stolen", "memory_gb", "read_mb", "written_mb", "disk_wait"]
UNIT = {"busy": "% busy", "waiting": "% waiting", "stolen": "% stolen", "memory_gb": "GB of memory", "read_mb": "MB read a second", "written_mb": "MB written a second"}
W = 640
# The first group is GitHub's green and the last is a sunrise. Both have light along the top.
blend = lambda name, *stops: f'<linearGradient id="{name}">' + "".join(f'<stop offset="{at}" stop-color="{c}"/>' for at, c in stops) + "</linearGradient>"
GLASS = ("<defs>" + blend("green", (0, "#0a241b"), (.45, "#08872b"), (.8, "#0fbf3e"), (1, "#5fed83"))
         + blend("sunrise", (0, "#1a1445"), (.28, "#5b2aa0"), (.56, "#c23f86"), (.78, "#f08a5d"), (.93, "#ffd9a0"), (1, "#fff8ea"))
         + '<linearGradient id="glass" x2="0" y2="1"><stop stop-color="#fff" stop-opacity=".34"/><stop offset=".42" stop-color="#fff" stop-opacity="0"/><stop offset=".42" stop-opacity="0"/><stop offset="1" stop-opacity=".2"/></linearGradient></defs>')
FILLS = {"#0fbf3e": "url(#green)", "#df7d52": "url(#sunrise)"}


def text(x, y, s, size=14, fill="#b5b5b5", at="start", more=""):
    return f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" fill="{fill}" text-anchor="{at}" {more}>{esc(str(s))}</text>'


def line(x1, y1, x2, y2, color="#262626", more=""):
    return f'<path d="M{x1:.1f} {y1:.1f}L{x2:.1f} {y2:.1f}" stroke="{color}" {more}/>'


def dot(x, y, color, tip, r=4.5):
    return f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{color}" stroke="#000" stroke-width="1.5"><title>{esc(tip)}</title></circle>'


def steps(top, n=5):
    """Round numbers from zero to about top."""
    for size in (s * 10 ** e for e in range(-3, 6) for s in (1, 2, 5)):
        if top / size <= n:
            return [size * i for i in range(int(top / size) + 1)]


def num(x):
    return f"{x:,.0f}" if x >= 10 or x == int(x) else f"{x:.1f}"


def took(s):
    return f"{s / 60:.1f} min" if s >= 120 else f"{s:.0f} s" if s >= 10 else f"{s:.1f} s"


def svg(h, title, body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {h:.0f}" role="img" aria-label="{esc(title)}" font-family="Geist,system-ui,sans-serif" fill="none" stroke-linecap="round" stroke-linejoin="round">{body}</svg>'


def key(groups, y=14):
    # Wide names take two columns.
    out, x = "", 0
    for i, (name, color, _) in enumerate(groups):
        x, y = (i % 2 * W / 2, 14 + i // 2 * 24) if len(groups) > 3 else (x, y)
        out += f'<circle cx="{x + 5}" cy="{y - 5}" r="5" fill="{color}"/>' + text(x + 17, y, name)
        x += 17 + 8.2 * len(name) + 20
    return out


def spread(labels, gap=17):
    """Moves labels apart, so that none is on top of another."""
    labels.sort()
    for i in range(1, len(labels)):
        labels[i][0] = max(labels[i][0], labels[i - 1][0] + gap)
    return labels


def head(a):
    return text(0, 22, a.title, 18, "#f5f5f5", more='font-weight="600"') if a.title else ""


def edge(names):
    """Where bars start, after their names."""
    return 180 if max(map(len, names)) > 10 else 92


def bar(y, left, name, color, seconds, top, say=None):
    right = 84
    box = lambda wide, fill: f'<rect x="{left}" y="{y}" width="{wide:.1f}" height="30" rx="6" fill="{fill}"/>'
    wide = (W - left - right) * seconds / top
    return (text(0, y + 20, name, 15) + box(W - left - right, "#111") + box(wide, FILLS.get(color, color)) + box(wide, "url(#glass)")
            + text(W - right + 14, y + 20, say or took(seconds), 16, "#fff", more='font-weight="600"'))


def bars(groups, a):
    """The middle run of each workload. Of two groups, a badge says how much faster the second is."""
    names = dict(n.split("=", 1) for n in a.name)
    out, y = GLASS, 22
    for w in a.order.split(",") if a.order else list(dict.fromkeys(r["workload"] for _, _, rs in groups for r in rs)):
        have = [(n, c, statistics.median(t)) for n, c, rs in groups if (t := [r["seconds"] for r in rs if r["workload"] == w])]
        out += text(0, y, names.get(w, w), 18, "#f5f5f5", more='font-weight="600"')
        x = have[0][2] / have[-1][2]
        if len(have) == 2 and x > 1.05:
            say = f"{x:.0f}x faster" if x >= 9.5 else f"{x:.1f}x faster"
            wide = 22 + 8 * len(say)
            out += f'<rect x="{W - wide}" y="{y - 19}" width="{wide}" height="27" rx="13.5" fill="#262626"/>' + text(W - wide / 2, y, say, 15, "#fff", "middle")
        y += 16
        for n, c, t in have:
            out += bar(y, edge(h[0] for h in have), n, c, t, max(h[2] for h in have))
            y += 40
        y += 44
    return svg(y - 54, "How long each took", out)


def chips(groups, a):
    """The middle run of one workload on each chip, for the first group, and then the other groups."""
    names = dict(n.split("=", 1) for n in a.name)
    by = {}
    for r in groups[0][2]:
        if r["workload"] == a.workload:
            by.setdefault(next((v for k, v in names.items() if k in r["cpu"]), r["cpu"]), []).append(r["seconds"])
    rows = sorted((statistics.median(t), n, groups[0][1]) for n, t in by.items())
    rows = [(statistics.median(r["seconds"] for r in rs if r["workload"] == a.workload), n, c) for n, c, rs in groups[1:]] + rows
    out, y = GLASS, 4
    for t, n, c in rows:
        out += bar(y, 180, n, c, t, max(r[0] for r in rows))
        y += 40
    return svg(y - 6, f"{a.workload}, on each chip", out)


def race(groups, a):
    left, right, up, h, col = 8, 150, 100 + 40 * bool(a.title), 360 + 40 * bool(a.title), SAMPLE.index(a.of)
    have = []
    for name, color, rs in groups:
        rs = sorted((r for r in rs if r["workload"] == a.workload and r["samples"]), key=lambda r: r["seconds"])
        if rs:
            have.append((name, color, rs[(len(rs) - 1) // 2]))
    long = max(r["seconds"] for _, _, r in have)
    sx, sy = lambda t: left + (W - left - right) * t / long, lambda v: up + (h - up) * (1 - v)
    out = line(left, sy(1), W - right, sy(1), "#777", 'stroke-dasharray="2 6"') + line(left, sy(0), W - right, sy(0))
    out += text(W - right + 16, sy(1) + 5, "Finish", 14) + text(W - right + 16, sy(0) + 5, "Start", 14) + head(a)
    for v in steps(long):
        out += text(sx(v), h + 24, f"{num(v)} seconds", 13, at="middle" if v else "start")
    ends = []
    for name, color, r in have:
        all_, sofar, d = sum(x[col] for x in r["samples"]), 0, [(0, 0)]
        for x in r["samples"]:
            sofar += x[col]
            d.append((x[0], sofar / all_))
        d.append((r["seconds"], 1))
        out += f'<path d="M{" L".join(f"{sx(t):.1f} {sy(v):.1f}" for t, v in d)}" stroke="{color}" stroke-width="3"/>' + dot(sx(r["seconds"]), sy(1), color, f"{name}, {took(r['seconds'])}", 7)
        ends.append([sx(r["seconds"]), name, took(r["seconds"])])
    # Names stand above the finish, higher up the closer they are.
    was, y = 1e9, up
    for x, name, t in sorted(ends, reverse=True):
        y = y - 44 if was - x < 150 else up - 40
        out += line(x, y + 22, x, up - 9, "#555") + text(x - 4, y, name, 14) + text(x - 4, y + 18, t, 16, "#fff", more='font-weight="600"')
        was = x
    return svg(h + 34, f"{a.workload}, as a race", out)


def runs(groups, a):
    """A dot for every run. Further left is faster."""
    names = dict(n.split("=", 1) for n in a.name)
    out, y, left, right = head(a), 22 + 40 * bool(a.title), edge(g[0] for g in groups), 156
    for w in a.order.split(",") if a.order else list(dict.fromkeys(r["workload"] for _, _, rs in groups for r in rs)):
        have = [(n, c, t) for n, c, rs in groups if (t := sorted(r["seconds"] for r in rs if r["workload"] == w))]
        sx = lambda s: left + 12 + (W - left - right - 24) * s / max(t[-1] for _, _, t in have)
        out += text(0, y, names.get(w, w), 18, "#f5f5f5", more='font-weight="600"')
        y += 16
        for n, c, t in have:
            out += text(0, y + 20, n, 15) + f'<rect x="{left}" y="{y}" width="{W - left - right}" height="30" rx="6" fill="#111"/>'
            out += "".join(dot(sx(s), y + 15, c, f"{n}, {took(s)}", 7) for s in t)
            lo, hi, mid = t[0], t[-1], took(statistics.median(t))
            say = mid if hi - lo < lo * .03 else f"{lo / 60:.1f} to {hi / 60:.1f} min" if hi >= 120 else f"{lo:.0f} to {hi:.0f} s"
            out += text(W - right + 14, y + 20, say, 16, "#fff", more='font-weight="600"')
            y += 40
        y += 34
    return svg(y - 8, "Every run", out + text(left, y - 18, "← Faster", 14) + text(W - right, y - 18, "Slower →", 14, at="end"))


def middle(groups, workload):
    """The middle run of each group, of those that were watched."""
    have = []
    for n, c, rs in groups:
        rs = sorted((r for r in rs if r["workload"] == workload and r["samples"]), key=lambda r: r["seconds"])
        if rs:
            have.append((n, c, rs[(len(rs) - 1) // 2]))
    return have


def speed(groups, a):
    """How much the middle run wrote each second, or read."""
    out, y, have = GLASS + head(a), 4 + 44 * bool(a.title), []
    for n, c, r in middle(groups, a.workload):
        have.append((sum(s[SAMPLE.index(a.of)] for s in r["samples"]) / r["seconds"], n, c))
    for v, n, c in have:
        out += bar(y, edge(h[1] for h in have), n, c, v, max(have)[0], f"{v:.0f} MB")
        y += 40
    return svg(y - 6, UNIT[a.of], out)


def busy(groups, a):
    """How hard the middle run worked, from start to finish. Bright is working and dark is waiting."""
    have = middle(groups, a.workload)
    out, y, left, right = head(a), 4 + 44 * bool(a.title), edge(h[0] for h in have), 84
    long = max(r["seconds"] for _, _, r in have)
    sx = lambda t: left + (W - left - right) * t / long
    for i, (n, c, r) in enumerate(have):
        out += text(0, y + 27, n, 15) + f'<clipPath id="{a.workload}{i}"><rect x="{left}" y="{y}" width="{sx(r["seconds"]) - left:.1f}" height="44" rx="6"/></clipPath><g clip-path="url(#{a.workload}{i})">'
        step = long / 100
        hard = []
        for k in range(int(r["seconds"] / step) + 1):
            near = [s[1] for s in r["samples"] if k * step <= s[0] < (k + 1) * step] or [r["samples"][-1][1]]
            hard.append(max(.2, round(sum(near) / len(near), 1)))
        # Neighbors that are alike are drawn as one, so that there are no seams.
        was = 0
        for k in range(1, len(hard) + 1):
            if k == len(hard) or hard[k] != hard[was]:
                out += f'<rect x="{sx(was * step):.1f}" y="{y}" width="{sx((k - was) * step) - left:.1f}" height="44" fill="{c}" fill-opacity="{hard[was]}"/>'
                was = k
        out += "</g>" + text(sx(r["seconds"]) + 14, y + 28, took(r["seconds"]), 16, "#fff", more='font-weight="600"')
        y += 54
    for m in steps(long / 60):
        out += text(sx(m * 60), y + 12, f"{m} min" if m else "Start", 13, at="middle" if m else "start")
    for x, o, say in ((left, 1, "Working hard"), (left + 136, .25, "Mostly waiting")):
        out += f'<rect x="{x}" y="{y + 34}" width="16" height="16" rx="4" fill="#fff" fill-opacity="{o}"/>' + text(x + 25, y + 47, say, 14)
    return svg(y + 54, "How hard each machine worked", out)


def cores(groups, a):
    left, right, up, h = 44, 170, 24, 340
    have = [(n, c, [r for r in rs if r["workload"] == a.workload]) for n, c, rs in groups]
    top = max(r["seconds"] for _, _, rs in have for r in rs) / 60
    most = max(r["cores"] for _, _, rs in have for r in rs)
    sx = lambda c: left + (W - left - right) * (c - 1) / max(most - 1, 1)
    sy = lambda m: up + (h - up) * (1 - m / (top * 1.05))
    out, ends, name_time = text(0, 12, f"{a.title}, in minutes" if a.title else "Minutes to build", 13), [], {}
    for v in steps(top):
        out += line(left, sy(v), W - right, sy(v)) + text(left - 10, sy(v) + 4, f"{v:g}", 13, at="end")
    for c in range(1, most + 1):
        out += text(sx(c), h + 22, c, 13, at="middle")
    out += text(sx(1), h + 44, "Cores the machine has", 13)
    for name, color, rs in have:
        by = {}
        for r in rs:
            by.setdefault(r["cores"], []).append(r["seconds"] / 60)
        mid = [(sx(c), sy(statistics.median(by[c]))) for c in sorted(by)]
        if mid:
            out += f'<path d="M{" L".join(f"{x:.1f} {y:.1f}" for x, y in mid)}" stroke="{color}" stroke-width="2"/>'
            out += "".join(dot(sx(c), sy(m := statistics.median(by[c])), color, f"{name}, {c} cores, {took(m * 60)}", 5) for c in by)
            ends.append([mid[-1][1], mid[-1][0], name, color])
            name_time[name] = took(60 * statistics.median(by[max(by)]))
    for y, x, name, color in spread(ends):
        out += text(x + 12, y + 5, f"{name}, {name_time[name]}", 14, "#f5f5f5")
    return svg(h + 50, f"{a.workload}, with more cores", out)


def time(groups, a):
    left, right, up, h, col = 48, 200, 24, 300, SAMPLE.index(a.of)
    scale = 100 if a.of in ("busy", "waiting", "stolen") else 1
    have = [(n, c, [r for r in rs if r["workload"] == a.workload and r["samples"]]) for n, c, rs in groups]
    # Rates are for a second, and samples are only about one apart.
    def points(r):
        was, out = 0, []
        for s in r["samples"]:
            out.append((s[0], s[col] * scale / (s[0] - was if a.of.endswith("_mb") else 1)))
            was = s[0]
        return out
    top = 100 if scale == 100 else max(v for _, _, rs in have for r in rs for _, v in points(r)) * 1.06
    long = max(r["seconds"] for _, _, rs in have for r in rs)
    sx, sy = lambda t: left + (W - left - right) * t / long, lambda v: up + (h - up) * (1 - v / top)
    out, ends = text(0, 12, UNIT.get(a.of, a.of), 13), []
    for v in steps(top, 4):
        out += line(left, sy(v), W - right, sy(v)) + text(left - 10, sy(v) + 4, num(v), 13, at="end")
    for v in steps(long):
        out += text(sx(v), h + 22, num(v), 13, at="middle")
    out += text(left, h + 44, "Seconds since the start", 13)
    for name, color, rs in have:
        rs = sorted(rs, key=lambda r: r["seconds"])
        mid = rs[(len(rs) - 1) // 2] if rs else None
        for r in rs:
            p = [(0, 0), *points(r), (r["seconds"], 0)]
            d = "M" + " L".join(f"{sx(t):.1f} {sy(v):.1f}" for t, v in p)
            out += f'<path d="{d}" stroke="{color}" ' + ('stroke-width="2"' if r is mid else 'stroke-opacity=".4"') + f'><title>{esc(name)}, {took(r["seconds"])}</title></path>'
        if mid:
            p = points(mid)
            ends.append([sy(max(v for _, v in p[len(p) // 2:])), sx(mid["seconds"]), f"{name}, {took(mid['seconds'])}", color])
    for y, x, name, color in spread(ends):
        out += text(x + 10, y + 4, name, 14, "#f5f5f5", more='paint-order="stroke" stroke="#000" stroke-width="5"')
    return svg(h + 50, f"{a.workload}, second by second", out)


NAMES = {"linux": "Building the Linux kernel", "postgres": "Building and testing Postgres", "go": "Building Go", "disk": "Writing a gigabyte to the disk"}
STYLE = """body{max-width:760px;margin:auto;padding:64px 24px;background:#000;color:#cfcfcf;font:17px/1.6 Geist,system-ui,sans-serif}
h1,h2{color:#fff;letter-spacing:-.03em;line-height:1.15}h1{font-size:44px;margin:0}h2{font-size:26px;margin:56px 0 20px}a{color:#fff}
figure{margin:0 0 20px;padding:22px 24px;border:1px solid #333;border-radius:14px}svg{display:block;width:100%}
div{overflow-x:auto}table{width:100%;border-collapse:collapse;font-size:15px}th{font-weight:500;color:#999;text-align:start}td,th{padding:9px 16px 9px 0;border-bottom:1px solid #262626;white-space:nowrap}"""


def report(rs):
    """A page with a chart of everything, and a table of the times."""
    order = list(dict.fromkeys(r["workload"] for r in rs))
    wheres = list(dict.fromkeys(r["where"] for r in rs))
    if len(wheres) > len(COLORS):
        raise SystemExit(f"a report can show {len(COLORS)} machines")
    # GitHub goes first and is green. The fastest goes last and is the sunrise.
    middles = lambda w: [statistics.median(r["seconds"] for r in rs if r["where"] == w and r["workload"] == x) for x in order if any(r["where"] == w and r["workload"] == x for r in rs)]
    wheres.sort(key=lambda w: (w != "github", -statistics.mean(map(math.log, middles(w)))))
    colors = iter(["#b04fb0", "#95b7de", "#f1e7d4", "#df7d52"][-len([w for w in wheres if w != "github"]):])
    every = [("GitHub" if w == "github" else w if len(w) <= 20 else w[:19] + "…", COLORS[0] if w == "github" else next(colors), [r for r in rs if r["where"] == w]) for w in wheres]
    # Each machine is shown at its best, which is with the most cores.
    best = [(n, c, [r for r in mine if r["cores"] == max(x["cores"] for x in mine if x["workload"] == r["workload"])]) for n, c, mine in every]
    ask = lambda **more: argparse.Namespace(**{"title": None, "name": [f"{k}={v}" for k, v in NAMES.items()], "order": ",".join(order), "of": "written_mb"} | more)
    # Workloads other than disk are builds.
    called = lambda w: NAMES.get(w, w)
    out = section("How long each took", bars(best, ask()), "The middle run of each. Shorter is better.") + section("Every run", runs(best, ask()), "Each dot is one run.")
    if grow := [w for w in order if len({r["cores"] for r in rs if r["workload"] == w}) > 1 and w != "disk"]:
        out += section("More cores", *(cores([g for g in every if any(r["workload"] == w for r in g[2])], ask(workload=w, title=called(w))) for w in grow))
    if worked := [w for w in order if w != "disk" and middle(best, w)]:
        out += section("How hard each machine worked", *(busy(best, ask(workload=w, title=called(w))) for w in worked))
    if middle(best, "disk"):
        out += section("The disk", race(best, ask(workload="disk")), speed(best, ask(workload="disk", title="How much each writes in a second")))
    rows = ""
    for w in order:
        for n, _, mine in every:
            for c in sorted({r["cores"] for r in mine if r["workload"] == w}):
                t = sorted(r["seconds"] for r in mine if r["workload"] == w and r["cores"] == c)
                rows += f"<tr><td>{esc(called(w))}<td>{esc(n)}<td>{c}<td>{len(t)}<td>{took(t[0])}<td>{took(statistics.median(t))}<td>{took(t[-1])}"
    chips = "".join(f"<tr><td>{esc(n)}<td>{esc(', '.join(sorted({r['cpu'] for r in mine})))}" for n, _, mine in every)
    out += section("The numbers", f"<table><tr><th>Test<th>Machine<th>Cores<th>Runs<th>Fastest<th>Middle<th>Slowest{rows}</table>", boxed=False)
    out += section("The machines", f"<table><tr><th>Machine<th>Chip{chips}</table>", boxed=False)
    day = min(r["start"] for r in rs)[:10]
    return f'''<!DOCTYPE html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Benchmark report</title>
<style>{STYLE}</style>
<h1>Benchmark report</h1>
<p>{len(rs)} run{"s" * (len(rs) != 1)}, from {day}. Made with <a href="https://github.com/testpilot-ci/benchtunnel">benchtunnel</a>.</p>
{out}</html>'''


def section(name, *parts, boxed=True):
    say = "".join(f"<p>{p}</p>" for p in parts if not p.startswith("<"))
    return f"<h2>{name}</h2>{say}" + "".join(f"<figure>{p}</figure>" if boxed else f"<div>{p}</div>" for p in parts if p.startswith("<")) + "\n"


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("chart", choices=["bars", "chips", "runs", "cores", "time", "race", "speed", "busy", "report"])
    p.add_argument("results", nargs="+")
    p.add_argument("--group", action="append", metavar="NAME=WHERE[:CPU[:CORES]]")
    p.add_argument("--workload", default="linux")
    p.add_argument("--of", default="busy", choices=SAMPLE[1:])
    p.add_argument("--order", help="workloads, with commas between")
    p.add_argument("--name", action="append", default=[], metavar="WORKLOAD=NAME", help="what to call a workload or a chip")
    p.add_argument("--title", help="a title for runs, cores, race, speed and busy")
    a = p.parse_args()
    rs = [r for f in a.results for r in map(json.loads, open(f)) if r["ok"]]
    if not rs:
        p.error("there are no results")
    if a.chart == "report":
        return print(report(rs))
    want = a.group or [f"{w}={w}" for w in dict.fromkeys(r["where"] for r in rs)]
    groups = [(g.partition("=")[0], c, []) for g, c in zip(want, COLORS if len(want) > 2 else COLORS[::2])]
    if len(want) > len(COLORS):
        p.error(f"a chart can show {len(COLORS)} groups")
    for r in rs:
        fits = None
        for g, (_, _, mine) in zip(want, groups):
            where, cpu, n = (g.partition("=")[2].split(":") + ["", ""])[:3]
            if r["where"] == where and cpu in r["cpu"] and n in ("", str(r["cores"])):
                fits = mine
        if fits is not None:
            fits.append(r)
    groups = [g for g in groups if g[2]]
    print({"bars": bars, "chips": chips, "runs": runs, "cores": cores, "time": time, "race": race, "speed": speed, "busy": busy}[a.chart](groups, a))


if __name__ == "__main__":
    main()
