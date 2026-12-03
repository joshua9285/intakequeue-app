"""Makes the SIMULATED RHU visits of 2020 to 2026 (about 70,000), one SQL file a year. NOT REAL PATIENTS.

Run:  python -X utf8 build_simulated_years.py <folder with IntakeQueue_Final_Datasets.xlsx>
Needs openpyxl. The seed is fixed, so the same visits come out every time.

1. Visits of a service in a year = its 2024 size (SERVICES) x the year (YEARS) x its pandemic factor.
2. They fall on the days the service is open, more in the weeks when its illnesses are in season.
3. Consultations get a diagnosis category, by the season and yearly level of the national weekly series.
4. Each day is played through the stations of the service's route (queue, priority lane, lunch break).
The weekly counts that train the forecast are counted from these visits (6h), so every page agrees.
"""
import collections, csv, datetime as dt, math, pathlib, random, re, statistics, sys
import openpyxl

SRC, OUT = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).parent
DATASET, WEEKLY = 100, 101  # fixed ids, so that the files can point to each other
NAME = "SIMULATED visits, 2020-2026"
WEEKLY_NAME = "SIMULATED weekly counts, 2020-2026"
SEED = 2035
LAST_DAY = dt.date(2026, 11, 27)

# Visits wanted in a whole year. 2026 stops at LAST_DAY.
YEARS = {2020: 7400, 2021: 8000, 2022: 9500, 2023: 10300, 2024: 10800, 2025: 11300, 2026: 11900}
PANDEMIC = (2020, 2021)
LOCKDOWN = (dt.date(2020, 3, 17), dt.date(2020, 5, 15), 0.35)  # community quarantine, share of visits that still came
ALWAYS_OPEN = {"S05", "S07", "S08", "S19"}  # not reduced by the lockdown
HOLIDAYS = {(1, 1), (4, 9), (5, 1), (6, 12), (11, 1), (11, 2), (11, 30), (12, 8), (12, 25), (12, 30), (12, 31)}
NOISE_KEEP, NOISE_SD = 0.8, 0.12

MWF, DAILY = (0, 2, 4), (0, 1, 2, 3, 4)
# service: 2024 visits, open weekdays, from, to, ages (low, high, usual), share of women, pandemic factor, room, basis
S = collections.namedtuple("S", "size days start end ages women pandemic room basis")
SERVICES = {
    "S01": S(3400, DAILY, 8, 16, (0, 88, 34), .56, .85, "doctor", "Assumption: most visits are consultations"),
    "S02": S(1550, (1,), 7.5, 16, (32, 90, 61), .60, .9, "doctor", "FHSIS 2024: 2,738 adults 20-59 risk-assessed (PhilPEN); part is outreach"),
    "S03": S(1000, (2,), 7.5, 12, (0, 1, 0), .49, .8, "nurse", "FHSIS 2024: 404 eligible infants, 159 fully immunized, several visits each"),
    "S04": S(450, (2,), 8.5, 12, (0, 12, 4), .49, .6, "doctor", "Assumption"),
    "S05": S(950, (3,), 7.5, 12, (15, 45, 27), 1, 1, "midwife", "FHSIS 2024: 207 births, 147 with 4 or more check-ups"),
    "S06": S(450, DAILY, 8, 12, (4, 70, 26), .58, .35, "dentist", "Assumption"),
    "S07": S(450, DAILY, 8, 15.5, (2, 80, 26), .47, .9, "nurse", "Assumption"),
    "S08": S(420, DAILY, 8, 15.5, (5, 85, 46), .38, .85, "doctor", "FHSIS 2024: 151 TB cases notified, 69 treated, monthly visits"),
    "S09": S(110, MWF, 13, 16.5, (10, 19, 15), .68, .5, "midwife", "AFHF poster (schedule); size assumed"),
    "S10": S(350, DAILY, 8, 15, (3, 85, 40), .58, .7, "lab", "Assumption"),
    "S11": S(350, DAILY, 8, 15.5, (18, 85, 44), .58, .6, "", "Assumption. Before 2025 stands for its forerunner, PhilHealth Konsulta"),
    "S12": S(260, DAILY, 15.5, 16.5, (25, 88, 58), .58, .6, "", "Assumption. Before 2025 stands for medicines under PhilHealth Konsulta"),
    "S13": S(90, (1,), 8, 11, (18, 45, 27), .5, .5, "office", "Assumption"),
    "S14": S(380, (1, 2, 3, 4), 13, 15.5, (15, 45, 29), .97, .85, "midwife", "Assumption"),
    "S15": S(90, (4,), 13, 15.5, (25, 60, 38), 1, .5, "midwife", "Assumption"),
    "S16": S(70, (4,), 13, 15, (15, 42, 27), 1, .7, "midwife", "Assumption"),
    "S17": S(220, DAILY, 8, 15.5, (18, 65, 35), .45, .8, "office", "Assumption"),
    "S18": S(380, DAILY, 8, 15.5, (18, 88, 52), .58, .9, "", "Assumption"),
    "S19": S(60, (0, 1, 2, 3, 4, 5, 6), 6, 20, (15, 43, 27), 1, 1, "midwife", "Assumption: most births are in hospitals"),
    "S20": S(160, MWF, 13, 16.5, (10, 19, 15), .55, .5, "nurse", "AFHF poster (schedule); size assumed"),
    "S21": S(70, MWF, 13, 16, (10, 19, 16), .6, .7, "nurse", "AFHF poster (schedule); size assumed"),
    "S22": S(110, MWF, 13, 16.5, (10, 19, 13), .55, .4, "nurse", "AFHF poster (schedule); size assumed"),
    "S23": S(90, MWF, 13, 16.5, (10, 19, 14), .75, .6, "nurse", "AFHF poster (schedule); size assumed"),
    "S24": S(90, MWF, 13, 16.5, (10, 19, 17), .75, .6, "midwife", "AFHF poster (schedule); size assumed"),
}
# Diagnosis categories of a service: share (assumed), national series for season and level, ages. Names are FHSIS.
ILI, ABD, TYPH, LEPTO, DENGUE = "Influenza-Like Illness (ILI)", "Acute Bloody Diarrhea", "Typhoid Fever", "Leptospirosis", "Dengue"
DIAGNOSES = {
    "S01": [
        ("Acute Respiratory Infection (>5 years old)", .26, ILI, (6, 88)), ("Acute Respiratory Infection (<5 years old)", .12, ILI, (0, 4)),
        ("Influenza-Like Illness", .10, ILI, (0, 88)), ("Acute Watery Diarrhea", .08, ABD, (0, 80)), ("Acute Bloody Diarrhea", .02, ABD, (0, 80)),
        ("Skin Diseases", .10, None, (0, 85)), ("Urinary Tract Infection", .08, None, (12, 85)), ("Hypertension", .07, None, (35, 88)),
        ("Pneumonia", .04, ILI, (0, 88)), ("Bronchitis", .04, ILI, (3, 88)), ("Fever of Unknown Origin", .03, DENGUE, (0, 70)),
        ("Acute Hemorrhagic Fever", .025, DENGUE, (2, 60)), ("Typhoid and Paratyphoid Fever", .02, TYPH, (4, 65)),
        ("Leptospirosis", .01, LEPTO, (12, 65)), ("Viral hepatitis", .005, None, (8, 65)),
    ],
    "S02": [("Hypertension", .88, None, (32, 90)), ("Diseases of the Heart", .08, None, (40, 90)), ("Chronic Obstructive Pulmonary Disease", .04, None, (40, 90))],
    "S04": [
        ("Acute Respiratory Infection (<5 years old)", .42, ILI, (0, 4)), ("Acute Respiratory Infection (>5 years old)", .18, ILI, (6, 12)),
        ("Acute Watery Diarrhea", .16, ABD, (0, 12)), ("Pneumonia", .10, ILI, (0, 12)), ("Skin Diseases", .14, None, (0, 12)),
    ],
    "S07": [("Animal Bites", 1, None, (2, 80))],
    "S08": [("Tuberculosis (all forms)", 1, None, (5, 85))],
}
SERVERS = {("ST1", ""): 1, ("ST2", ""): 1, ("ST4", ""): 1, ("ST3", "doctor"): 2, ("ST3", "nurse"): 1, ("ST3", "midwife"): 1, ("ST3", "dentist"): 1, ("ST3", "lab"): 1, ("ST3", "office"): 1}
SHARE_OUTSIDE, SHARE_PWD, SHARE_PHARMACY, WALK = .05, .03, .70, 1.0
ONLINE = .17  # Zhang et al. (2014): 17% used web booking

rng = random.Random(SEED)
setup = (OUT.parent / "samples" / "1_setup.sql").read_text(encoding="utf8")
names = dict(re.findall(r"\('(S\d\d)', '((?:[^']|'')*)', '[A-Z]'", setup))
route = collections.defaultdict(list)
for s, st, optional, minutes in re.findall(r"\('(S\d\d)', '(ST\d)', \d, (true|false), (\d+)\)", setup):
    route[s].append((st, optional == "true", int(minutes)))
assert set(names) == set(SERVICES) == set(route)

book = openpyxl.load_workbook(SRC / "IntakeQueue_Final_Datasets.xlsx", data_only=True)


def rows(sheet):
    return [r for r in book[sheet].iter_rows(min_row=4, values_only=True) if r[0] is not None]


heads = rows("ref_barangay")[0]
pop, label = heads.index("pop_2024"), heads.index("barangay_name")
places = [(str(r[0]), r[pop], r[label]) for r in rows("ref_barangay")[1:] if len(str(r[0])) == 10 and r[pop]]
assert len(places) == 23
places.append(("0000000000", 0, "Outside Luisiana"))
morbidity = {r[2]: r[0] for r in rows("ref_morbidity_fhsis42")[1:]}

# Season (52 numbers that average 1) and yearly level of the national series.
national = collections.defaultdict(dict)
for y, w, disease, cases, *_ in rows("ts_disease_weekly_ph")[1:]:
    if cases is not None and cases >= 0:
        national[disease][y, w] = cases


def season(disease):
    per_week = collections.defaultdict(list)
    for y in (2017, 2018, 2019, 2022, 2023):
        year = {w: c for (yy, w), c in national[disease].items() if yy == y and w <= 52}
        for w, c in year.items():
            per_week[w].append(c / statistics.mean(year.values()))
    raw = [statistics.mean(per_week[w]) for w in range(1, 53)]
    smooth = [statistics.mean(raw[(i + d) % 52] for d in range(-2, 3)) for i in range(52)]
    return [v / statistics.mean(smooth) for v in smooth]


def level(disease):
    """Compared with 2023, from the weeks that were reported; softened, as the RHU is one small town."""
    mean = {y: statistics.mean(c for (yy, _), c in national[disease].items() if yy == y) for y in range(2020, 2024)}
    out = {y: math.sqrt(mean[y] / mean[2023]) for y in mean}
    for y in (2024, 2025, 2026):  # no national figures in the file
        out[y] = math.exp(rng.gauss(0.03, 0.10))
    return out


SEASON = {d: season(d) for d in (ILI, ABD, TYPH, LEPTO, DENGUE)} | {None: [1.0] * 52}
LEVEL = {d: level(d) for d in (ILI, ABD, TYPH, LEPTO, DENGUE)} | {None: {y: 1.0 for y in YEARS}}

# Slow ups and downs of each category, week by week through the seven years.
first = dt.date(2019, 12, 30)
noise = {}
for d in sorted({d[0] for v in DIAGNOSES.values() for d in v} | set(SERVICES)):
    v, out = 0.0, []
    for _ in range(370):
        v = NOISE_KEEP * v + rng.gauss(0, NOISE_SD)
        out.append(math.exp(v))
    noise[d] = out


def week_no(day):
    return (day - first).days // 7


def weight(diagnosis, day):
    name, share, series, _ = diagnosis
    return share * SEASON[series][min(day.isocalendar()[1], 52) - 1] * LEVEL[series][day.year] * noise[name][week_no(day)]


def open_days(service, year):
    s, day = SERVICES[service], dt.date(year, 1, 1)
    while day.year == year and day <= LAST_DAY:
        if day.weekday() in s.days and (service == "S19" or (day.month, day.day) not in HOLIDAYS):
            yield day
        day += dt.timedelta(1)


def day_weight(service, day):
    w = sum(weight(d, day) for d in DIAGNOSES[service]) if service in DIAGNOSES else noise[service][week_no(day)]
    if LOCKDOWN[0] <= day <= LOCKDOWN[1] and service not in ALWAYS_OPEN:
        w *= LOCKDOWN[2]
    return w


barangay_factor = {
    s: [p * math.exp(rng.gauss(0, 0.22)) if p else 0 for _, p, _ in places] for s in [*SERVICES, *morbidity]
}


def age_of(low, high, usual):
    return int(min(high, max(low, rng.triangular(low, high + 1, usual))))


def patient(service, day):
    s = SERVICES[service]
    diagnosis = None
    if service in DIAGNOSES:
        options = DIAGNOSES[service]
        diagnosis = rng.choices(options, [weight(d, day) for d in options])[0]
    low, high = diagnosis[3] if diagnosis else s.ages[:2]
    age = age_of(low, high, min(high, max(low, s.ages[2])))
    women = rng.random() < s.women
    pregnant = women and (service in ("S05", "S19") or (15 <= age <= 45 and rng.random() < .06))
    priority = "Senior citizen" if age >= 60 else "Pregnant" if pregnant else "PWD" if rng.random() < SHARE_PWD else "None"
    factor = barangay_factor[diagnosis[0] if diagnosis else service]
    place = 23 if rng.random() < SHARE_OUTSIDE else rng.choices(range(24), factor)[0]
    morning = s.start < 12 and (s.end <= 12 or rng.random() < .72)
    if s.start >= 12:
        at = s.start + (s.end - s.start) * rng.betavariate(1.3, 2.0)
    elif morning:
        at = s.start + (min(s.end, 11.5) - s.start) * rng.betavariate(1.3, 2.0)
    else:
        at = 13 + (s.end - 13) * rng.betavariate(1.3, 2.0)
    return {
        "service": service, "morbidity": morbidity[diagnosis[0]] if diagnosis else "", "age": age, "women": women, "priority": priority,
        "place": place, "online": service != "S19" and rng.random() < ONLINE * (.6 if day.year < 2023 else 1.2),
        "pharmacy": any(o for _, o, _ in route[service]) and rng.random() < SHARE_PHARMACY, "arrival": round(at * 60, 1),
    }


def play(people):
    """Takes one day's patients through their stations. Times are minutes after midnight, to 0.1."""
    for p in people:
        p["steps"], p["ready"] = [], p["arrival"]
        p["todo"] = [(st, m) for st, o, m in route[p["service"]] if not o or p["pharmacy"]]
    for station in ("ST1", "ST2", "ST3", "ST4"):
        lines = collections.defaultdict(list)
        for p in people:
            if any(st == station for st, _ in p["todo"]):
                lines[SERVICES[p["service"]].room if station == "ST3" else ""].append(p)
        for room, line in lines.items():
            free = [0.0] * SERVERS[station, room]
            while line:
                k = free.index(min(free))
                now = max(free[k], min(p["ready"] for p in line))
                if 720 <= now < 780 and not all(p["service"] == "S19" for p in line):
                    now = 780.0
                here = [p for p in line if p["ready"] <= now]
                p = min(here, key=lambda p: (p["priority"] == "None", p["ready"]))
                line.remove(p)
                minutes = dict(p["todo"])[station]
                took = max(0.5, round(rng.triangular(.5 * minutes, 1.5 * minutes, .9 * minutes), 1))
                start = round(now, 1)
                free[k] = start + took
                p["steps"].append((station, round(start - p["ready"], 1), took))
                p["ready"] = round(start + took + WALK, 1)
    return people


def tenths(v):
    return str(round(v * 10))


def lit(v):
    return "'" + str(v).replace("'", "''") + "'"


PRIORITY = ["None", "Senior citizen", "PWD", "Pregnant"]
header = "-- SIMULATED DATA - NOT REAL PATIENTS. Made by build_simulated_years.py. Safe to run again: existing rows are kept.\n"
totals, per_service, waits, table = {}, collections.Counter(), collections.defaultdict(list), []
weekly = collections.defaultdict(lambda: [0] * (week_no(LAST_DAY) + 1))
for year, wanted in YEARS.items():
    size = {s: v.size * (v.pandemic if year in PANDEMIC else 1) for s, v in SERVICES.items()}
    part = 1 if year < 2026 else (LAST_DAY - dt.date(2026, 1, 1)).days / 365
    by_day = collections.defaultdict(list)
    for s in SERVICES:
        days = list(open_days(s, year))
        n = round(wanted * part * size[s] / sum(size.values()) * math.exp(rng.gauss(0, .05)))
        for day in rng.choices(days, [day_weight(s, d) for d in days], k=n):
            by_day[day].append(patient(s, day))
    lines, count = [], 0
    for day in sorted(by_day):
        people = sorted(play(by_day[day]), key=lambda p: p["arrival"])
        items = []
        for n, p in enumerate(people, 1):
            flags = (0 if p["women"] else 1) + 2 * p["online"] + 4 * p["pharmacy"] + 8 * PRIORITY.index(p["priority"])
            items.append(",".join([
                p["service"][1:], str(p["place"]), str(p["age"]), str(flags), p["morbidity"][1:], tenths(p["arrival"]),
                *(f"{tenths(w)},{tenths(t)}" for _, w, t in p["steps"]),
            ]))
            wait = sum(w for _, w, _ in p["steps"])
            if p["morbidity"]:
                weekly[p["morbidity"], places[p["place"]][0]][week_no(day)] += 1
            waits[year].append(wait)
            per_service[year, p["service"]] += 1
            table.append([f"Q-{day:%Y%m%d}-{n:03d}", day, day.strftime("%A"), names[p["service"]], p["morbidity"], places[p["place"]][2], "F" if p["women"] else "M", p["age"], p["priority"],
                          "Online appointment" if p["online"] else "Walk-in", round(wait, 1), round(p["ready"] - WALK - p["arrival"], 1)])
        count += len(items)
        lines.append(f"{day:%Y%m%d}|" + ";".join(items))
    totals[year] = count
    routes = ",".join(f"({int(s[1:])},{lit(''.join(st[2] for st, _, _ in r))},{lit(''.join(st[2] for st, o, _ in r if not o))})" for s, r in route.items())
    sql = header + f"""-- {year}: {count} visits. One line a day; each visit is: service, place, age, flags, diagnosis, arrival, then wait and
-- service time at each station of its route, in tenths of a minute.
begin;
with days as (
  select to_date(split_part(l, '|', 1), 'YYYYMMDD') as d, split_part(l, '|', 2) as items
    from regexp_split_to_table($data${chr(10).join(lines)}$data$, E'\\n') l
), raw as (
  select d, n, string_to_array(x, ',') as a from days, regexp_split_to_table(items, ';') with ordinality t(x, n)
), places as (
  select (array[{','.join(lit(c) for c, _, _ in places)}])[i + 1] as code, i from generate_series(0, 23) i
), read as (
  select r.d, r.n, s.service_id, s.name as service_name, b.psgc10, b.barangay_name, a[3]::int as age, a[4]::int as f, nullif(a[5], '') as m,
         a[6]::int as arr, a[7:]::int[] as t, case when a[4]::int & 4 = 4 then q.whole else q.must end as route
    from raw r
    join (values {routes}) q(no, whole, must) on q.no = r.a[1]::int
    join public.services s on s.service_id = 'S' || lpad(r.a[1], 2, '0')
    join places p on p.i = r.a[2]::int join public.ref_barangay b on b.psgc10 = p.code
), steps as (
  select read.*, k.*, (select sum(x) from unnest(t) with ordinality u(x, i) where i % 2 = 1)::int as waited,
         (select coalesce(sum(t[2 * i - 1]), 0) from generate_series(1, length(route)) i where substr(route, i, 1) <= '3')::int as before_consult,
         (select sum(x) from unnest(t) x)::int + {round(WALK * 10)} * (length(route) - 1) as inside
    from read cross join lateral (
      select array_agg(case when i > 0 then arr + {round(WALK * 10)} * (i - 1) + (select sum(x) from unnest(t[1:2 * i - 1]) x)::int end order by st) as starts,
             array_agg(case when i > 0 then arr + {round(WALK * 10)} * (i - 1) + (select sum(x) from unnest(t[1:2 * i]) x)::int end order by st) as ends,
             array_agg(case when i > 0 then t[2 * i - 1] end order by st) as waits
        from (select st, strpos(route, st::text) as i from generate_series(1, 4) st) z) k
)
insert into public.simulated_visits (dataset_id, ticket_no, visit_date, weekday, booking_type, priority_group, sex, age_years, age_group,
  barangay_psgc10, barangay_name, service_id, service_name, morbidity_id, needs_pharmacy, arrival,
  st1_start, st1_end, st1_wait_min, st2_start, st2_end, st2_wait_min, st3_start, st3_end, st3_wait_min, st4_start, st4_end, st4_wait_min,
  wait_before_consult_min, total_wait_min, time_in_rhu_min)
select {DATASET}, 'Q-' || to_char(d, 'YYYYMMDD') || '-' || lpad(n::text, 3, '0'), d, to_char(d, 'FMDay'),
  case when f & 2 = 2 then 'Online appointment' else 'Walk-in' end, (array['None','Senior citizen','PWD','Pregnant'])[(f >> 3) + 1],
  (case when f & 1 = 1 then 'M' else 'F' end)::public.sex, age,
  case when age < 5 then '0-4' when age < 10 then '5-9' when age < 20 then '10-19' when age < 60 then '20-59' else '60+' end,
  psgc10, barangay_name, service_id, service_name, 'M' || m, f & 4 = 4, time '00:00' + arr * interval '6 seconds',
  time '00:00' + starts[1] * interval '6 seconds', time '00:00' + ends[1] * interval '6 seconds', waits[1] / 10.0,
  time '00:00' + starts[2] * interval '6 seconds', time '00:00' + ends[2] * interval '6 seconds', waits[2] / 10.0,
  time '00:00' + starts[3] * interval '6 seconds', time '00:00' + ends[3] * interval '6 seconds', waits[3] / 10.0,
  time '00:00' + starts[4] * interval '6 seconds', time '00:00' + ends[4] * interval '6 seconds', waits[4] / 10.0,
  before_consult / 10.0, waited / 10.0, inside / 10.0
from steps
on conflict do nothing;
commit;
"""
    path = OUT / f"6{'abcdefg'[year - 2020]}_simulated_{year}.sql"
    path.write_text(sql, encoding="utf8", newline="\n")
    print(path.name, count, "visits", round(len(sql) / 1024), "KB", "mean wait", round(statistics.mean(waits[year]), 1), "max", max(waits[year]))

total = sum(totals.values())
params = [
    ("seed", SEED, "Fixed, so the dataset can be made again"),
    ("last_day", LAST_DAY, "2026 is not a whole year"),
    *((f"visits_{y}", n, "About 10,000 a year; fewer in 2020-2021 (assumption)") for y, n in totals.items()),
    *((f"size_2024: {s} {names[s]}", v.size, v.basis) for s, v in SERVICES.items()),
    *((f"pandemic_factor: {s}", v.pandemic, "Assumption, 2020 and 2021") for s, v in SERVICES.items() if v.pandemic != 1),
    ("lockdown", "17 Mar to 15 May 2020, 35% of visits", "Assumption; not for prenatal, animal bite, TB and births"),
    *((f"diagnosis: {s} {d}", share, f"Share assumed. Season and level: {series or 'level'}" + (" (national weekly series 2017-2023; 2024-2026 level assumed)" if series else "")) for s, v in DIAGNOSES.items() for d, share, series, _ in v),
    ("barangay", "pop_2024 x lognormal factor, sd 0.22; 5% outside", "Population: ref_barangay. Rest: assumption"),
    ("open_days", "Posted service days; closed on fixed holidays", "services.schedule_note; not yet confirmed by the RHU"),
    ("minutes", "Route minutes x 0.5 to 1.5", "service_stations.expected_minutes"),
    ("servers", ", ".join(f"{a} {b} {n}".replace("  ", " ") for (a, b), n in SERVERS.items()), "Assumption"),
    ("priority", "Seniors, PWD and pregnant first", "Assumption"),
    ("online_booking", "10% to 2022, 20% after", "Zhang et al. (2014): 17% used web booking; the change is an assumption"),
    ("needs_pharmacy", SHARE_PHARMACY, "Assumption"),
    ("weekly_noise", f"AR(1), keeps {NOISE_KEEP}, sd {NOISE_SD}", "Assumption"),
]
(OUT / "6_0_start_simulated_years.sql").write_text(header + f"""-- Run first, after the migration 20261203120000_simulated_years.sql.
begin;
insert into public.simulated_datasets (id, name, kind, file_name, description, row_count, is_active) overriding system value values
  ({DATASET}, {lit(NAME)}, 'visits', '6a to 6g', 'SIMULATED - NOT REAL PATIENTS. Made by build_simulated_years.py', {total}, false)
on conflict do nothing;
insert into public.simulation_parameters (dataset_id, parameter, value, basis) values
{(',' + chr(10)).join(f"({DATASET}," + ','.join(map(lit, p)) + ')' for p in params)}
on conflict do nothing;
commit;
""", encoding="utf8", newline="\n")
(OUT / "6h_finish_simulated_years.sql").write_text(header + f"""-- Run last. Counts the weekly cases from the visits, shows the new datasets and hides the old ones (nothing is deleted).
begin;
do $$ begin
  if (select count(*) from public.simulated_visits where dataset_id = {DATASET}) <> {total} then
    raise exception 'Some years are missing: % of {total} visits. Run 6a to 6g first.', (select count(*) from public.simulated_visits where dataset_id = {DATASET});
  end if;
end $$;
insert into public.simulated_datasets (id, name, kind, file_name, description, is_active, counted_from) overriding system value values
  ({WEEKLY}, {lit(WEEKLY_NAME)}, 'weekly_counts', '6h', 'SIMULATED - NOT REAL CASES. Counted from dataset {DATASET}', false, {DATASET})
on conflict do nothing;
insert into public.simulated_weekly_counts (dataset_id, barangay_psgc10, morbidity_id, year, week, cases)
select {WEEKLY}, barangay_psgc10, morbidity_id, extract(isoyear from visit_date), extract(week from visit_date), count(*)
  from public.simulated_visits where dataset_id = {DATASET} and morbidity_id is not null group by 2, 3, 4, 5
on conflict do nothing;
update public.simulated_datasets set row_count = (select count(*) from public.simulated_weekly_counts where dataset_id = {WEEKLY}) where id = {WEEKLY};
update public.simulated_datasets set is_active = id in ({DATASET}, {WEEKLY})
 where name in ({lit(NAME)}, {lit(WEEKLY_NAME)}, 'SIMULATED visits (520 visits, 2 to 27 Nov 2026)', 'SIMULATED weekly counts, 2024-2026');
select setval(pg_get_serial_sequence('public.simulated_datasets', 'id'), (select max(id) from public.simulated_datasets));
commit;
analyze public.simulated_visits;
""", encoding="utf8", newline="\n")
with open(SRC / "IntakeQueue_SIMULATED_visits_2020_2026.csv", "w", newline="", encoding="utf-8-sig") as f:
    w = csv.writer(f)
    w.writerow(["ticket_no", "visit_date", "weekday", "service", "morbidity_id", "barangay", "sex", "age_years", "priority_group", "booking_type", "total_wait_min", "time_in_rhu_min"])
    w.writerows(table)
label_of = {v: k for k, v in morbidity.items()}
(OUT / "weekly_counts_2020_2026.txt").write_text(
    "# SIMULATED. Cases each ISO week from 30 Dec 2019, one line a category and barangay. Same numbers as 6h; read by tool/evaluate_forecast.dart.\n"
    + "\n".join(f"{label_of[m]}|{b}|{','.join(map(str, c))}" for (m, b), c in sorted(weekly.items())) + "\n", encoding="utf8", newline="\n")
print("total", total)
for s in SERVICES:
    print(s, [per_service[y, s] for y in YEARS])
