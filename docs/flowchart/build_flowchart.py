"""Build the IntakeQueue system flowchart.

    python build_flowchart.py            -> checks + IntakeQueue-System-Flowchart.html
Output also includes figures-print.html (one figure per page) for PDF export.
"""
import re
import sys
from html import escape
from pathlib import Path

from fcengine import ACTORS
from figures import FIGS, CONNECTORS

HERE = Path(__file__).parent


def res(s):
    """Turn {@key} tokens into figure numbers; unknown keys raise an error."""
    keys = {f.key: f.num for f in FIGS}
    return re.sub(r"\{@(\w+)\}", lambda m: str(keys[m.group(1)]), s)


def number_and_build():
    for i, f in enumerate(FIGS, 1):
        f.num = i
    bykey = {f.key: f for f in FIGS}
    # figure references are written as {@key} and become numbers here
    for f in FIGS:
        f.title, f.about = res(f.title), res(f.about)
        for nd in f.order:
            nd.text = res(nd.text)
            nd.lines = nd.text.split("\n") if nd.text else []
            nd.desc = res(nd.desc) if nd.desc else nd.desc
            nd.cap = res(nd.cap) if nd.cap else nd.cap
    for f in FIGS:
        f.build()
    # off-page connector consistency
    probs = []
    for f in FIGS:
        for nd in f.order:
            if nd.kind in ("opin", "opout") and nd.text not in CONNECTORS:
                probs.append(f"{f.key}: unknown connector {nd.text}")
    for letter, (meaning, key) in CONNECTORS.items():
        ins = [f.key for f in FIGS for nd in f.order if nd.kind == "opin" and nd.text == letter]
        outs = [f for f in FIGS for nd in f.order if nd.kind == "opout" and nd.text == letter]
        if ins != [key]:
            probs.append(f"connector {letter}: received in {ins}, expected [{key}]")
        if not outs:
            probs.append(f"connector {letter}: no figure sends to it")
    # captions of incoming connectors list where they come from
    for f in FIGS:
        for nd in f.order:
            if nd.kind == "opin":
                src = sorted({g.num for g in FIGS for m in g.order
                              if m.kind == "opout" and m.text == nd.text and g is not f})
                nd.cap = "from Fig. " + ", ".join(str(s) for s in src)
            if nd.kind == "opout":
                tgt = bykey[CONNECTORS[nd.text][1]]
                if tgt is not f and f"Fig. {tgt.num}" not in (nd.cap or ""):
                    probs.append(f"{f.key}: connector {nd.text} caption '{nd.cap}' should say Fig. {tgt.num}")
    # put connector captions on a side no arrow uses
    for f in FIGS:
        for nd in f.order:
            if nd.kind not in ("opin", "opout"):
                continue
            sides = {e.s for e in f.edges if e.a == nd.id} | {e.t for e in f.edges if e.b == nd.id}
            if "R" in sides:
                nd.cap_side = "l"
            elif "L" in sides:
                nd.cap_side = "r"
    for f in FIGS:
        for p in f.check():
            probs.append(f"Fig {f.num} ({f.key}): {p}")
    return probs


LEGEND_SHAPES = [
    ("start", "Terminator", "Start or end of a flow"),
    ("proc", "Process", "An action by a person or by the system"),
    ("dec", "Decision", "A question; each exit is labelled"),
    ("io", "Input", "Data typed or selected on a screen"),
    ("man", "Manual operation", "Done by hand, outside the system"),
    ("disp", "Display", "Shown on a screen, map or chart"),
    ("db", "Stored data", "Centralized database"),
    ("conn", "On-page connector", "Continues at the circle with the same number"),
    ("opout", "Off-page connector", "Continues on the figure named beside it"),
]


def legend_svg(kind):
    from fcengine import Fig
    f = Fig("lg", "", "")
    f.num = 0
    text = {"start": "Start", "conn": "1", "opout": "B"}.get(kind, "")
    nd = f.n("a", 0, 0, kind, text, "none", code=False,
             w={"start": 70, "proc": 70, "dec": 74, "io": 74, "man": 74, "disp": 74, "db": 60}.get(kind))
    if kind == "dec":
        nd.h = 42
    elif kind in ("proc", "io", "man", "disp"):
        nd.h = 34
    elif kind == "db":
        nd.h = 40
    f.layout()
    s = f.draw_node(nd)
    x, y = nd.x, nd.y
    return (f'<svg viewBox="{x-40} {y-24} 80 48" width="80" height="48" '
            f'xmlns="http://www.w3.org/2000/svg">{s}</svg>')


CSS = """
:root{color-scheme:light dark;--bg:light-dark(#f4f5f7,#121417);--paper:#ffffff;--ink:light-dark(#16202c,#e8ebef);--muted:light-dark(#4f5b68,#a9b2bc);--rule:light-dark(#d5dae0,#2c3238);--accent:light-dark(#1f4e8c,#8db6ec);--card:light-dark(#ffffff,#1a1e23)}
:root[data-theme=light]{color-scheme:light}:root[data-theme=dark]{color-scheme:dark}
*{box-sizing:border-box;min-width:0}
body{background:var(--bg);color:var(--ink);font:16px/1.55 Arial,Helvetica,sans-serif;overflow-x:clip;margin:0}
.band{padding-block:clamp(24px,4vw,48px);padding-left:max(5vw,16px,env(safe-area-inset-left,0px));padding-right:max(5vw,16px,env(safe-area-inset-right,0px))}
.wrap{max-width:1180px;margin:0 auto}
h1{font-size:clamp(30px,4.2vw,44px);line-height:1.08;letter-spacing:-.02em;margin:0 0 10px}
h2{font-size:26px;line-height:1.15;letter-spacing:-.01em;margin:0 0 6px}
h3{font-size:18px;margin:22px 0 8px}
p{margin:0 0 10px;max-width:72ch}
.lead{font-size:17px;color:var(--muted)}
.top{background:#1f2a37;color:#fff;margin-top:calc(-1*env(safe-area-inset-top,0px));padding-top:calc(env(safe-area-inset-top,0px) + 2.4rem)}
.top .lead{color:#c9d3df}
.top a{color:#fff}
.stats{display:grid;grid-template-columns:repeat(auto-fit,minmax(9em,1fr));gap:10px 24px;margin-top:22px;max-width:900px}
.stats b{display:block;font-size:30px;line-height:1.1}
.stats span{font-size:14px;color:#c9d3df}
.legend{display:grid;grid-template-columns:repeat(auto-fit,minmax(250px,1fr));gap:8px 20px;margin-top:12px}
.lg{display:flex;align-items:center;gap:10px;font-size:14px}
.lg svg{flex:none;background:#fff;border-radius:4px}
.lg b{display:block;font-size:14px}
.sw{display:inline-block;width:18px;height:14px;border:1.5px solid;border-radius:3px;vertical-align:-2px;margin-right:6px}
.actors{display:flex;flex-wrap:wrap;gap:8px 18px;font-size:14px;margin-top:10px}
.toc{columns:2 320px;font-size:15px;margin:12px 0 0;padding-left:20px}
.toc li{break-inside:avoid;margin-bottom:3px}
.toc a{color:var(--accent)}
.figure{background:var(--card);border:1px solid var(--rule);border-radius:8px;padding:clamp(14px,2.4vw,26px);margin-top:26px}
.figure h2 span{color:var(--muted);font-weight:400}
.fwrap{overflow-x:auto;background:#fff;border:1px solid #e3e6ea;border-radius:6px;margin:14px 0 4px;padding:6px}
.fwrap svg{display:block;margin:0 auto;max-width:100%;height:auto;min-width:640px}
svg .nt{font:12.5px Arial,Helvetica,sans-serif;fill:#14202c}
svg .tt{font:600 12.5px Arial,Helvetica,sans-serif;fill:#fff}
svg .cn{font:700 14px Arial,Helvetica,sans-serif;fill:#14202c}
svg .cap{font:11.5px Arial,Helvetica,sans-serif;fill:#4a5562}
svg .lbl{font:600 11.5px Arial,Helvetica,sans-serif;fill:#14202c;paint-order:stroke;stroke:#fff;stroke-width:4px}
svg .code{font:700 10px Arial,Helvetica,sans-serif;fill:#fff}
details{margin-top:8px}
summary{cursor:pointer;color:var(--accent);font-weight:600;font-size:15px;padding:6px 0}
table{border-collapse:collapse;width:100%;font-size:14px;margin-top:6px}
th,td{text-align:left;vertical-align:top;padding:7px 8px;border-bottom:1px solid var(--rule)}
th{font-size:13px;color:var(--muted);font-weight:600}
td.c{white-space:nowrap;font-weight:700}
td.a{white-space:nowrap}
.scroll{overflow-x:auto}
.grid2{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,420px),1fr));gap:18px 28px}
.note{border-left:4px solid #c7781a;background:light-dark(#fdf6ea,#2a2216);padding:12px 16px;border-radius:0 6px 6px 0;margin-top:14px}
.ok{color:light-dark(#1f6b3f,#7fd3a0);font-weight:700}
ul{margin:6px 0 10px;padding-left:20px}
li{margin-bottom:4px}
@media(max-width:600px){table{font-size:13px}th,td{padding:6px 4px}.stack thead{display:none}.stack tr{display:grid;padding-block:8px;border-bottom:1px solid var(--rule)}.stack td{display:flex;justify-content:space-between;gap:12px;border:0;padding:2px 0;white-space:normal}.stack td::before{content:attr(data-l);color:var(--muted);font-weight:600;flex:none}}
"""

COVERAGE = [
    ("Objective 1: Queue management module (organizes and monitors patients by service or office)",
     "Fig. {@queue} to {@display}: one queue number per visit, a queue per station, call next, recall, skip, re-queue, transfer, live monitoring, timestamps."),
    ("Objective 2: Barangay health service mapping module (patients by barangay and service availed)",
     "Fig. {@reports} (right): heat map of counts by barangay and service, Outside Luisiana listed separately, descriptive only."),
    ("Objective 3: Integration into one centralized system",
     "Fig. {@ov} and {@db}: patient site, staff site and display share one database; every change is broadcast in real time."),
    ("Objective 4: Evaluation (functionality, usability, efficiency, reliability)",
     "Fig. {@research}: test cases, system logs, pilot test, 5-point Likert questionnaire, weighted average mean."),
]

SCOPE_IN = [
    ("Patient dashboard (patient site)", "Fig. {@acct} to {@status}"),
    ("Online appointment scheduling", "Fig. {@book}, {@manage}"),
    ("Digital patient intake: basic information only, with consent", "Fig. {@acct}, {@walkin}"),
    ("Walk-in registration by front-desk staff", "Fig. {@walkin}"),
    ("Family members under one account (shared phone)", "Fig. {@fam}"),
    ("Front-desk booking for patients without a phone", "Fig. {@exc}"),
    ("Staff dashboard; accounts created by admin only", "Fig. {@staff}, {@admin}"),
    ("Queue management per station (4 RHU stations)", "Fig. {@queue} to {@service}"),
    ("Public queue display with numbers only, no names", "Fig. {@display}, {@db}"),
    ("Clinical information by authorized health staff only (vital signs, diagnosis category)", "Fig. {@service}"),
    ("Patient volume and waiting-time reports, export or print", "Fig. {@reports}"),
    ("Barangay health service map", "Fig. {@reports}"),
    ("Simulated datasets, kept apart from pilot records", "Fig. {@admin2}"),
    ("Predictive analytics on simulated data, staff review", "Fig. {@predict}"),
    ("Centralized database, access limited by role", "Fig. {@db}"),
    ("Audit log and Data Privacy Act requests", "Fig. {@fixes}, {@admin2}"),
    ("Working through an outage", "Fig. {@outage}"),
    ("Prototype and pilot test at RHU Luisiana", "Fig. {@research}"),
]

SCOPE_OUT = [
    "SMS notifications: status reaches the patient through the dashboard and the public display instead (Fig. {@status}, {@display}).",
    "E-prescription: pharmacy dispensing is a manual operation (Fig. {@service}).",
    "Computerized diagnosis: the health professional selects the diagnosis category (Fig. {@service}); prediction never diagnoses (Fig. {@predict}).",
    "Replacing or integrating with iClinicSys and FHSIS: no flow sends data to them; IntakeQueue runs on its own.",
    "Full-scale, long-term deployment: the flow ends with the pilot test and evaluation (Fig. {@research}).",
    "Native mobile or desktop apps: every entry point is a web browser (Fig. {@acct}, {@display}).",
]

SITUATIONS = [
    "Patient declines the privacy consent (online or at the desk)",
    "Minor patient: parent or guardian details required",
    "Invalid or incomplete form entries",
    "Login email already used (shared phone numbers allowed)",
    "Possible duplicate patient record (flagged, never auto-merged)",
    "Wrong password and password reset",
    "Deactivated staff account",
    "Service not offered on that day or suspended",
    "Slot full, closed day, or past date",
    "Double booking for the same service and date",
    "Two patients taking the last slot at the same time",
    "Patient backs out before confirming",
    "Reschedule and cancel; past appointments are read-only",
    "RHU schedule change affecting existing bookings",
    "No booking found, wrong date, cancelled or no-show booking at the desk",
    "Identity does not match the booking",
    "Late arrival after the no-show cutoff",
    "Walk-in without a phone; returning walk-in patient",
    "Walk-in capacity reached for the day",
    "Second service on the same day (same queue number)",
    "Priority patients (senior, PWD, pregnant) confirmed by staff",
    "Empty station queue",
    "Two staff pressing Call next at the same time",
    "Patient does not respond: recall, then skip",
    "Skipped patient returns, or never returns",
    "Patient at the wrong station: transfer",
    "Implausible vital-sign values",
    "Missing required station fields (e.g., diagnosis category)",
    "Referral to another facility after consultation",
    "No medicine prescribed: pharmacy step removed",
    "Additional service added during the visit",
    "Display loses its internet connection",
    "Open queue entries at closing time; daily number reset",
    "Reports with no records for the period",
    "Patients from outside Luisiana or unknown barangay",
    "Too little data for a prediction",
    "Request without login, or outside the user's role",
    "Family members sharing one phone number",
    "Emergency case served outside the queue",
    "Patient leaves mid-visit and tells staff",
    "Front desk books for a patient without a phone",
    "Station closed or without staff mid-day",
    "Staff undoes a wrong skip, completion or transfer",
    "Correcting vital signs or a diagnosis category",
    "System or internet outage: paper fallback, encode later",
    "Report export or printing",
    "Loading a simulated dataset with invalid rows",
    "Admin reviewing the audit log",
    "Patient withdraws consent or asks to delete data",
]

TO_CONFIRM = [
    "Final list of services and which stations each one passes through.",
    "Service schedules (days and hours), booking window, slot length and capacity per slot.",
    "Daily walk-in capacity per service, if any.",
    "No-show cutoff (how late a booked patient can be).",
    "Priority groups and whether priority patients go first at every station.",
    "Recall limit and how long staff wait before skipping.",
    "Where a returning skipped patient goes back in line.",
    "Diagnosis-category list (grouped after FHSIS morbidity reporting).",
    "How patients from outside Luisiana are treated on the map.",
    "Minimum number of weeks before a prediction is shown.",
]

THESIS_NOTES = [
    ("Likert scale points disagree.",
     "Chapter II (System Quality section) says usability is measured with a <b>10-point</b> Likert scale, "
     "while Chapter III (Research Instrument) says <b>five-point</b> and the interpretation table runs 1.00 to 5.00. "
     "The flowchart follows Chapter III; Chapter II should be corrected to five-point."),
    ("Predictive method is named three ways.",
     "Chapter II and III mention moving average, exponential smoothing and regression. Fig. {@predict} uses "
     "a moving-average baseline against one simple model, picking the one with lower error on held-out weeks. "
     "The team should name the one simple model it actually builds."),
    ("Prediction placement.",
     "Chapter I says predictive analytics 'may help'; Chapter III lists it as a coded feature. "
     "Fig. {@predict} treats it as a required feature built last, on simulated data, as the locked scope says."),
]


def table_for(f):
    rows = []
    for nd in f.order:
        if not nd.coded:
            continue
        who = ACTORS[nd.actor][0]
        title = " ".join(nd.text.split("\n"))
        desc = nd.desc or ""
        rows.append(f'<tr><td class="c" data-l="Step">{nd.code}</td>'
                    f'<td data-l="What"><b>{escape(title)}</b>'
                    f'{"<br>" + escape(desc) if desc else ""}</td>'
                    f'<td class="a" data-l="Who">{escape(who)}</td></tr>')
    if not rows:
        return ""
    return ('<details open><summary>Step-by-step description</summary><div class="scroll">'
            '<table class="stack"><thead><tr><th>Step</th><th>What happens</th><th>Who</th></tr></thead>'
            '<tbody>' + "".join(rows) + '</tbody></table></div></details>')


def page():
    n_steps = sum(1 for f in FIGS for nd in f.order if nd.coded)
    n_dec = sum(1 for f in FIGS for nd in f.order if nd.kind == "dec")
    out = []
    out.append('<title>IntakeQueue System Flowchart</title>')
    out.append('<meta name="claude:viewport-fit-sides" content="cover">')
    out.append(f"<style>{CSS}</style>")
    out.append('<header class="band top"><div class="wrap">')
    out.append('<h1>IntakeQueue System Flowchart</h1>')
    out.append('<p class="lead">Development of Integrated Queue Management and Barangay Health Service '
               'Mapping System for Rural Health Units. Built from the final Chapters I to III and the '
               'patient flow of RHU Luisiana: Vital Signs, PhilHealth / assessment / photo consent, '
               'Consultation, Pharmacy.</p>')
    out.append('<div class="stats">'
               f'<div><b>{len(FIGS)}</b><span>figures</span></div>'
               f'<div><b>{n_steps}</b><span>numbered steps</span></div>'
               f'<div><b>{n_dec}</b><span>decision points</span></div>'
               f'<div><b>{len(SITUATIONS)}</b><span>situations handled</span></div>'
               '</div></div></header>')

    # legend + toc
    out.append('<section class="band"><div class="wrap">')
    out.append('<h2>How to read the figures</h2>')
    out.append('<p>Standard flowchart symbols. Every decision exit is labelled. The number on each box '
               '(e.g., 3.4) matches the step table under its figure. Colour shows who performs the step. '
               'A small cylinder on a box means the step saves to the centralized database.</p>')
    out.append('<div class="legend">')
    for kind, name, what in LEGEND_SHAPES:
        out.append(f'<div class="lg">{legend_svg(kind)}<div><b>{name}</b>{what}</div></div>')
    out.append('</div><div class="actors">')
    for key in ("pat", "desk", "hw", "staff", "adm", "sys", "res"):
        nm, fill, stroke = ACTORS[key]
        out.append(f'<span><i class="sw" style="background:{fill};border-color:{stroke}"></i>{nm}</span>')
    out.append('</div>')
    out.append('<h3>Off-page connectors</h3><div class="scroll"><table class="stack"><thead><tr>'
               '<th>Letter</th><th>Continues to</th><th>Sent from</th></tr></thead><tbody>')
    bykey = {f.key: f for f in FIGS}
    for letter, (meaning, key) in CONNECTORS.items():
        src = sorted({g.num for g in FIGS for m in g.order if m.kind == "opout" and m.text == letter})
        out.append(f'<tr><td class="c" data-l="Letter">{letter}</td>'
                   f'<td data-l="Continues to">{escape(meaning)}, Fig. {bykey[key].num}</td>'
                   f'<td data-l="Sent from">Fig. {", ".join(map(str, src))}</td></tr>')
    out.append('</tbody></table></div>')
    out.append('<h3>Figures</h3><ol class="toc">')
    for f in FIGS:
        out.append(f'<li><a href="#fig-{f.num}">{escape(f.title)}</a></li>')
    out.append('</ol></div></section>')

    out.append('<main class="band" style="padding-top:0"><div class="wrap">')
    for f in FIGS:
        out.append(f'<section class="figure" id="fig-{f.num}">')
        out.append(f'<h2><span>Figure {f.num}.</span> {escape(f.title)}</h2>')
        out.append(f'<p>{escape(f.about)}</p>')
        out.append(f'<div class="fwrap">{f.svg()}</div>')
        out.append(table_for(f))
        out.append('</section>')

    # coverage
    out.append('<section class="figure" id="coverage"><h2>Coverage check against Chapter I</h2>')
    out.append('<div class="grid2"><div><h3>Objectives</h3><ul>')
    for a, b in COVERAGE:
        out.append(f'<li><b>{escape(a)}.</b> {escape(b)}</li>')
    out.append('</ul><h3>In scope, and where it is drawn</h3><div class="scroll"><table class="stack"><thead><tr>'
               '<th>Scope item</th><th>Figure</th></tr></thead><tbody>')
    for a, b in SCOPE_IN:
        out.append(f'<tr><td data-l="Item">{escape(a)}</td><td class="a" data-l="Figure">{b}</td></tr>')
    out.append('</tbody></table></div></div><div><h3>Limitations: deliberately not in any flow</h3><ul>')
    for s in SCOPE_OUT:
        out.append(f'<li>{escape(s)}</li>')
    out.append('</ul><h3>Placeholders the RHU still has to confirm</h3>'
               '<p>The flow already has a step for each; only the values are pending (admin configuration, Fig. {@admin}).</p><ul>')
    for s in TO_CONFIRM:
        out.append(f'<li>{escape(s)}</li>')
    out.append('</ul></div></div>')
    out.append(f'<h3>Situations covered ({len(SITUATIONS)})</h3><ul style="columns:2 300px">')
    for s in SITUATIONS:
        out.append(f'<li>{escape(s)}</li>')
    out.append('</ul>')
    out.append('<h3>Found in the chapters while building this</h3>')
    for a, b in THESIS_NOTES:
        out.append(f'<div class="note"><b>{escape(a)}</b> {b}</div>')
    out.append('</section></div></main>')
    return "\n".join(out)


PRINT_CSS = """
@page{size:Letter portrait;margin:0.6in}
body{font:11pt Arial,Helvetica,sans-serif;color:#000;margin:0}
.pg{page-break-after:always;display:flex;flex-direction:column;height:9.75in}
.pg:last-child{page-break-after:auto}
.pg h2{font-size:13pt;margin:0 0 4pt}
.pg p{font-size:9.5pt;margin:0 0 6pt;color:#333}
.pg .fig{flex:1;min-height:0;display:flex;align-items:flex-start;justify-content:center}
.pg svg{max-width:100%;max-height:100%;width:auto;height:auto}
svg .nt{font:12.5px Arial,Helvetica,sans-serif;fill:#000}
svg .tt{font:600 12.5px Arial,Helvetica,sans-serif;fill:#fff}
svg .cn{font:700 14px Arial,Helvetica,sans-serif;fill:#000}
svg .cap{font:11.5px Arial,Helvetica,sans-serif;fill:#333}
svg .lbl{font:600 11.5px Arial,Helvetica,sans-serif;fill:#000;paint-order:stroke;stroke:#fff;stroke-width:4px}
svg .code{font:700 10px Arial,Helvetica,sans-serif;fill:#fff}
table{border-collapse:collapse;width:100%;font-size:9pt}
th,td{text-align:left;vertical-align:top;padding:3pt 5pt;border-bottom:0.5pt solid #bbb}
td.c,td.a{white-space:nowrap}
.tbl{page-break-after:always}
"""


def print_page(with_tables=True):
    out = ['<!doctype html><html><head><meta charset="utf-8"><title>IntakeQueue System Flowchart</title>',
           f'<style>{PRINT_CSS}</style></head><body>']
    for f in FIGS:
        out.append('<div class="pg">')
        out.append(f'<h2>Figure {f.num}. {escape(f.title)}</h2><p>{escape(f.about)}</p>')
        out.append(f'<div class="fig">{f.svg()}</div></div>')
        if with_tables:
            rows = "".join(
                f'<tr><td class="c">{nd.code}</td><td><b>{escape(" ".join(nd.text.splitlines()))}</b>'
                f'{" " + escape(nd.desc) if nd.desc else ""}</td><td class="a">{escape(ACTORS[nd.actor][0])}</td></tr>'
                for nd in f.order if nd.coded)
            if rows:
                out.append(f'<div class="tbl"><h2 style="font-size:12pt">Figure {f.num} steps</h2>'
                           f'<table><thead><tr><th>Step</th><th>What happens</th><th>Who</th></tr></thead>'
                           f'<tbody>{rows}</tbody></table></div>')
    out.append('</body></html>')
    return "\n".join(out)


if __name__ == "__main__":
    probs = number_and_build()
    for p in probs:
        print("PROBLEM:", p)
    (HERE / "IntakeQueue-System-Flowchart.html").write_text(res(page()), encoding="utf-8")
    (HERE / "figures-print.html").write_text(res(print_page()), encoding="utf-8")
    (HERE / "figures-only.html").write_text(res(print_page(False)), encoding="utf-8")
    print(f"{len(FIGS)} figures, {len(probs)} problem(s)")
    sys.exit(1 if probs else 0)
