"""The Map tab: a bird's-eye view of the whole project, from which every page is one click away.

Three layers: (1) the devices and the way traffic takes, each box linking to a card (what it is, its state, its
pages, its scripts); (2) the journey: phases as columns, devices as lanes, each step from gen_guide.STEPS (one source,
the Plan tab's) coloured by status, the first "next" step marked YOU ARE HERE; (3) situations: "I want to" and
"It broke", each to the right section. Links name pages as docs/<file> (.html pages and .md guides); build_docs.py
turns them into tab links and reports any link to a missing anchor.
"""
import html
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_guide  # noqa: E402
from md2html import slug  # noqa: E402

e = html.escape


def md(file, heading=None):   # a link target in a Markdown guide (its heading's anchor)
    return f"{file}#{slug(heading)}" if heading else file


PHASES = ["Prepare", "Servers", "Clients", "Routers", "Russia", "Maintain"]
LANES = [("probes", "Plan and probes (Russian PC)"), ("server", "Servers (A, C, B)"), ("mac", "Computer and phone clients"),
         ("router", "Travel routers (BERYL)"), ("people", "People and day 1")]

# devices: id, label, sub-label, x, y, state, pages [(text, link)], scripts
DEVICES = [
    ("clients", "Phone, computer", "on WORK Wi-Fi or cable", 20, 40, "Need no VPN app behind the router; v2rayN when away from it.",
     [("macOS VPN settings", md("MACOS-VPN-SETTINGS.md")), ("v2rayN on macOS", md("V2RAYN-MACOS.md")), ("Field check", md("FIELD-CHECK.md"))],
     ["mac/field-client-check.sh", "mac/clean-state.sh", "mac/watch-vpn.sh"]),
    ("beryl", "BERYL-7C95", "MAIN; BERYL-150F spare", 300, 40, "BERYL-7C95 stays frozen. BERYL-150F has OpenWrt and Podkop. Duality setup comes first next session.",
     [("Duality on BERYL-150F", "duality-beryl.html#session"), ("Router setup", "router-setup.html"), ("Travel: any Wi-Fi", "router-setup.html#travel"), ("Cookbook: router", md("COOKBOOK.md", "Router")),
      ("Speed", md("SPEED.md"))],
     ["mac/router-guide.sh", "mac/router-reach.sh", "mac/router-vpn-check.sh", "router/state.sh", "router/perf.sh"]),
    ("tplink", "TPLINK-2195", "home router", 580, 40, "On the provider's line (tied to it, L62); BERYL's WAN goes into its LAN socket.",
     [("Speed: modes M1-M3", md("SPEED.md")), ("Provider line", md("SPEED.md", "BERYL on the provider's line (without TPLINK-2195)"))],
     ["mac/speed-test.sh", "router/wan-mac.sh"]),
    ("provider", "Provider", "and the filter (TSPU)", 860, 40, "Blocks Cloudflare at times on this network (L58); filters VPN-like traffic in Russia.",
     [("VPN explained", "vpn-explained.html"), ("Field check", md("FIELD-CHECK.md"))], ["mac/diagnose-links.sh"]),
    ("server", "Server C", "VLESS + Reality; A, B", 1140, 40, "C in use (camouflage moved 5 Dec); A expiring; B planned.",
     [("Camouflage", md("CAMOUFLAGE.md")), ("New server", md("NEW-SERVER.md")), ("Cookbook: server", md("COOKBOOK.md", "Server"))],
     ["server/reality-check.sh", "server/change-camouflage.sh", "mac/check-server.sh"]),
    ("probe", "Russian PC", "probe, Remote Desktop", 860, 180, "Used for phases 0-2b; SOCKS mode only.",
     [("Plan", "#tab-plan")], ["tools/build-ru-probe.sh"]),
]
LINKS = [("clients", "beryl", "WORK"), ("beryl", "tplink", "cable or Wi-Fi"), ("tplink", "provider", "line"),
         ("provider", "server", "tunnel (Reality)")]

SITUATIONS = [
    ("I want to", [
        ("Set up Duality on BERYL-150F", "duality-beryl.html#session", None),
        ("Set up a router from scratch", "router-setup.html", "bash mac/router-guide.sh"),
        ("Use the router on a hotel or cafe Wi-Fi", "router-setup.html#travel", None),
        ("Change a password, the Wi-Fi name or key", md("COOKBOOK.md", "Router"), None),
        ("Put a new server link into the router", md("COOKBOOK.md", "Put a new server link into the router (new link, new SNI, another server)"), None),
        ("Check every link from a new network", md("FIELD-CHECK.md"), "bash mac/diagnose-links.sh <links file>"),
        ("Measure speed in a mode", md("SPEED.md"), "bash mac/speed-test.sh --label <mode>"),
        ("Set up a new server", md("NEW-SERVER.md"), None),
    ]),
    ("It broke", [
        ("v2rayN shows connected, nothing loads", md("FIELD-CHECK.md"), "bash mac/field-client-check.sh --label now"),
        ("Every client times out, the server looks fine", md("CAMOUFLAGE.md"), "server/reality-check.sh, then change-camouflage.sh"),
        ("The computer cannot reach the router", "router-setup.html#problems", "bash mac/router-reach.sh"),
        ("The router lost its settings after a reboot", "router-setup.html#problems", "router/state.sh"),
        ("The router has no internet", "router-setup.html#problems", "router/uplink.sh"),
        ("Failures come and go", md("FIELD-CHECK.md"), "bash mac/watch-vpn.sh --label <what>"),
        ("Something stayed after quitting a VPN app", md("COOKBOOK.md", "The computer"), "bash mac/clean-state.sh"),
    ]),
]

CSS = """
.map{--g:#00754f;--n:#0072B2;--p:#6b6a66;--l:#8a5a00;max-width:72rem;margin:0 auto;padding:1.25rem 24px 3rem;font:16px/1.5 var(--sh-font,system-ui)}
.map h1{font-size:1.9rem;margin:.2rem 0 .3rem} .map h2{font-size:1.3rem;margin:2.2rem 0 .6rem;border-top:1px solid #d9d7d2;padding-top:.8rem}
.map .lead{color:#52514e;max-width:70ch}
.map svg{width:100%;height:auto;display:block;font-family:inherit}
.map .dev rect{fill:#f2f1ee;stroke:#6b6a66;stroke-width:1.5;rx:6} .map .dev.on rect{fill:#e6f3ee;stroke:var(--g);stroke-width:2}
.map .dev text{font-size:15px;font-weight:600;fill:#1b1b1a;text-anchor:middle} .map .dev text.s{font-size:12px;font-weight:400;fill:#52514e}
.map .dev:hover rect,.map .dev:focus rect{stroke:var(--n);stroke-width:3}
.map .lk{stroke:#6b6a66;stroke-width:2;fill:none} .map .lk.t{stroke:var(--g);stroke-dasharray:6 4;stroke-width:2.5}
.map .lkl{font-size:12px;fill:#52514e;text-anchor:middle}
.map .cards{display:grid;grid-template-columns:repeat(auto-fill,minmax(15rem,1fr));gap:.75rem}
.map .cardn{border:1px solid #d9d7d2;border-radius:6px;padding:.7rem .85rem;background:#fff}
.map .cardn h3{margin:0 0 .25rem;font-size:1.02rem} .map .cardn p{margin:.2rem 0;font-size:.9rem}
.map .cardn ul{margin:.3rem 0 0;padding-left:1.1rem;font-size:.88rem} .map .cardn code{font-size:.8rem}
.map table.jr{border-collapse:collapse;width:100%;table-layout:fixed;font-size:.85rem}
.map .jr th,.map .jr td{border:1px solid #d9d7d2;padding:.35rem;vertical-align:top}
.map .jr th{background:#f2f1ee;text-align:left;font-weight:600} .map .jr th.lane{width:9.5rem}
.map .jr a{display:block;margin:0 0 .3rem;padding:.25rem .35rem;border-radius:4px;text-decoration:none;color:#1b1b1a;border-left:4px solid}
.map .jr a.done{border-color:var(--g);background:#e6f3ee} .map .jr a.next{border-color:var(--n);background:#e8f2f9;font-weight:600}
.map .jr a.planned{border-color:var(--p);background:#f6f5f2} .map .jr a.later{border-color:#bdbbb5;background:#fff;color:#52514e}
.map .jr a.now{border-color:var(--l);background:#fdf3e2}
.map .jr a.here{outline:3px solid var(--n);outline-offset:1px} .map .here-tag{display:block;font-size:.72rem;letter-spacing:.04em;color:var(--n);font-weight:700}
.map .legend{font-size:.85rem;color:#52514e} .map .legend span{display:inline-block;padding:0 .4rem;margin-right:.5rem;border-left:4px solid}
.map .sit{display:grid;grid-template-columns:1fr 1fr;gap:1.2rem} .map .sit ul{padding-left:1.1rem} .map .sit li{margin:.3rem 0}
.map .sit code{font-size:.8rem;color:#52514e}
@media (max-width:50rem){.map .sit{grid-template-columns:1fr} .map table.jr{font-size:.78rem}}
@media print{.map .jr a.here{outline:2px solid #000}}
"""


def svg():
    w, h = 180, 70
    pos = {d[0]: (d[3], d[4]) for d in DEVICES}
    parts = []
    for a, b, label in LINKS:
        (x1, y1), (x2, y2) = pos[a], pos[b]
        cls = "lk t" if a == "provider" else "lk"
        parts.append(f'<path class="{cls}" d="M{x1 + w} {y1 + h / 2} L{x2} {y2 + h / 2}"/>'
                     f'<text class="lkl" x="{(x1 + w + x2) / 2}" y="{y1 + h / 2 - 8}">{e(label)}</text>')   # the gap (100) holds the label
    (px, py), (rx, ry) = pos["provider"], pos["probe"]
    parts.append(f'<path class="lk" d="M{px + w / 2} {py + h} L{rx + w / 2} {ry}"/>'
                 f'<text class="lkl" x="{px + w / 2 + 60}" y="{py + h + 30}">tests from Russia</text>')
    for d in DEVICES:
        did, label, sub, x, y = d[:5]
        on = " on" if did in ("beryl", "server", "clients") else ""
        parts.append(f'<a href="#node-{did}" class="dev{on}"><rect x="{x}" y="{y}" width="{w}" height="{h}"/>'
                     f'<text x="{x + w / 2}" y="{y + 30}">{e(label)}</text><text class="s" x="{x + w / 2}" y="{y + 50}">{e(sub)}</text></a>')
    return f'<svg viewBox="0 0 1340 270" role="img" aria-label="The devices and the way traffic takes">{"".join(parts)}</svg>'


def cards():
    out = []
    for did, label, sub, _x, _y, state, pages, scripts in DEVICES:
        out.append(f'<section class="cardn" id="node-{did}"><h3>{e(label)}</h3><p>{e(sub)}</p><p><b>Now:</b> {e(state)}</p>'
                   "<ul>" + "".join(f'<li><a href="{link_href(lnk)}">{e(t)}</a></li>' for t, lnk in pages) + "</ul>"
                   "<ul>" + "".join(f"<li><code>{e(s)}</code></li>" for s in scripts) + "</ul></section>")
    return '<div class="cards">' + "".join(out) + "</div>"


def link_href(lnk):
    if lnk.startswith("#"):
        return lnk
    return "docs/" + lnk


def journey():
    steps = gen_guide.STEPS
    here = next((s["id"] for s in steps if s["status"] in ("now", "next")), None)
    head = '<tr><th class="lane"></th>' + "".join(f"<th>{e(p)}</th>" for p in PHASES) + "</tr>"
    rows = []
    for lane, lane_label in LANES:
        cells = []
        for ph in PHASES:
            items = [s for s in steps if s["lane"] == lane and s["phase"] == ph]
            cells.append("<td>" + "".join(
                f'<a class="{s["status"]}{" here" if s["id"] == here else ""}" href="#plan-step-{s["id"]}">'
                + ('<span class="here-tag">YOU ARE HERE</span>' if s["id"] == here else "")
                + f'{s["n"]:02d} {e(s["title"])} <small>({e(s["date"])})</small></a>' for s in items) + "</td>")
        rows.append(f'<tr><th class="lane">{e(lane_label)}</th>{"".join(cells)}</tr>')
    legend = ('<p class="legend"><span style="border-color:var(--g)">done</span><span style="border-color:var(--n)">next</span>'
              '<span style="border-color:var(--p)">planned</span><span style="border-color:#bdbbb5">later</span>'
              ' Each box opens its step in the Plan tab (result, what we did, lessons).</p>')
    return legend + f'<table class="jr"><thead>{head}</thead><tbody>{"".join(rows)}</tbody></table>'


def situations():
    cols = []
    for title, items in SITUATIONS:
        cols.append(f"<div><h3>{e(title)}</h3><ul>" + "".join(
            f'<li><a href="{link_href(lnk)}">{e(t)}</a>' + (f"<br><code>{e(cmd)}</code>" if cmd else "") + "</li>"
            for t, lnk, cmd in items) + "</ul></div>")
    return '<div class="sit">' + "".join(cols) + "</div>"


def build():
    done = sum(1 for s in gen_guide.STEPS if s["status"] == "done")
    here = next((s for s in gen_guide.STEPS if s["status"] in ("now", "next")), None)
    where = f'Step {here["n"]:02d}: <a href="#plan-step-{here["id"]}">{e(here["title"])}</a>' if here else "nothing open"
    body = f"""<main class="map">
<h1>Map: where everything is</h1>
<p class="lead">The whole project at a glance. <b>You are here:</b> {where} ({done} of {len(gen_guide.STEPS)} steps done).
Click a device for its pages and scripts, a step for its details, or start from a situation at the bottom.</p>
<h2 id="devices">1. The devices and the way traffic takes</h2>
{svg()}
{cards()}
<h2 id="journey">2. The journey: phases and devices</h2>
{journey()}
<h2 id="situations">3. Start from a situation</h2>
{situations()}
</main>"""
    return f"<!doctype html><html><head><style>{CSS}</style></head><body>{body}</body></html>"
