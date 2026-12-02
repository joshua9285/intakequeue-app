"""Makes the SIMULATED weekly case counts that train and test the possible-trends forecast.

Run:  python build_weekly_counts.py <folder with IntakeQueue_Final_Datasets.xlsx>
Needs openpyxl. The seed is fixed, so the same numbers come out every time.

How one week of one barangay is made:
  expected = yearly average of the category (assumed, in PARAMS)
           x share of the barangay (its 2024 population, times a fixed random factor)
           x season (shape of the national weekly series, or a level line)
           x level of the year (random) x slow ups and downs (AR(1) noise, shared by the municipality)
  cases    = random Poisson number with that expected value
"""
import collections, math, pathlib, random, statistics, sys
import openpyxl

SRC, OUT = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).parent
NAME = "SIMULATED weekly counts, 2024-2026"
SEED = 2031
WEEKS = [(y, w) for y in (2024, 2025, 2026) for w in range(1, 53) if (y, w) <= (2026, 48)]

# FHSIS category: (assumed cases a week in all of Luisiana, national series for the season or None)
CATEGORIES = {
    "Acute Respiratory Infection (>5 years old)": (40, "Influenza-Like Illness (ILI)"),
    "Acute Watery Diarrhea": (11, "Acute Bloody Diarrhea"),
    "Acute Bloody Diarrhea": (4, "Acute Bloody Diarrhea"),
    "Hypertension": (30, None),
    "Influenza-Like Illness": (16, "Influenza-Like Illness (ILI)"),
    "Typhoid and Paratyphoid Fever": (4, "Typhoid Fever"),
}
SEASON_YEARS = (2017, 2018, 2019, 2022, 2023)  # 2020 and 2021 left out: reporting changed in the pandemic
NOISE_KEEP, NOISE_SD, YEAR_SD, BARANGAY_SD = 0.85, 0.10, 0.08, 0.25
PARAMS = [
    ("seed", SEED, "Fixed, so the dataset can be made again"),
    ("weeks", f"{len(WEEKS)} (2024 week 1 to 2026 week 48)", "Assumption: three seasons, so the time of year can be learned"),
    *((f"cases_per_week: {c}", n, "ASSUMED, not from RHU records") for c, (n, _) in CATEGORIES.items()),
    *((f"season: {c}", s or "none", "Shape of the national weekly series (ts_disease_weekly_ph), 2017-2019 and 2022-2023, smoothed over 5 weeks" if s else "Level through the year") for c, (_, s) in CATEGORIES.items()),
    ("barangay_share", "pop_2024 x lognormal factor, sd 0.25", "Population: ref_barangay. Factor: assumption"),
    ("year_level_sd", YEAR_SD, "Assumption"),
    ("weekly_noise", f"AR(1), keeps {NOISE_KEEP}, sd {NOISE_SD}", "Assumption: high or low weeks come in runs"),
    ("count_noise", "Poisson", "Usual for counts"),
]

book = openpyxl.load_workbook(SRC / "IntakeQueue_Final_Datasets.xlsx", data_only=True)


def rows(sheet):
    return [r for r in book[sheet].iter_rows(min_row=4, values_only=True) if r[0] is not None]


national = collections.defaultdict(dict)
for year, week, disease, cases, *_ in rows("ts_disease_weekly_ph")[1:]:
    if cases is not None and cases >= 0:
        national[disease][year, week] = cases


def season(disease):
    """Average of each week compared with its year, smoothed; 52 numbers that average 1."""
    if disease is None:
        return [1.0] * 52
    per_week = collections.defaultdict(list)
    for y in SEASON_YEARS:
        year = {w: c for (yy, w), c in national[disease].items() if yy == y and w <= 52}
        for w, c in year.items():
            per_week[w].append(c / statistics.mean(year.values()))
    raw = [statistics.mean(per_week[w]) for w in range(1, 53)]
    smooth = [statistics.mean(raw[(i + d) % 52] for d in range(-2, 3)) for i in range(52)]
    return [v / statistics.mean(smooth) for v in smooth]


rng = random.Random(SEED)


def poisson(mean):
    limit, k, p = math.exp(-mean), 0, rng.random()
    while p > limit:
        k, p = k + 1, p * rng.random()
    return k


heads = rows("ref_barangay")[0]
pop = heads.index("pop_2024")
barangays = [(str(r[0]), r[pop]) for r in rows("ref_barangay")[1:] if len(str(r[0])) == 10 and r[pop]]
assert len(barangays) == 23, len(barangays)
ids = {r[2]: r[0] for r in rows("ref_morbidity_fhsis42")[1:]}
out, total = [], 0
for category, (average, series) in CATEGORIES.items():
    curve = season(series)
    share = {b: p * math.exp(rng.gauss(0, BARANGAY_SD)) for b, p in barangays}
    level = {y: math.exp(rng.gauss(0, YEAR_SD)) for y in (2024, 2025, 2026)}
    noise, week_level = 0.0, []
    for y, w in WEEKS:
        noise = NOISE_KEEP * noise + rng.gauss(0, NOISE_SD)
        week_level.append(average * curve[w - 1] * level[y] * math.exp(noise))
    for b, _ in barangays:
        counts = [poisson(v * share[b] / sum(share.values())) for v in week_level]
        total += sum(c > 0 for c in counts)
        out.append(f"('{b}','{ids[category]}','{{{','.join(map(str, counts))}}}')")


def lit(v):
    return "'" + str(v).replace("'", "''") + "'"


ds = f"(select id from public.simulated_datasets where name = {lit(NAME)})"
sql = f"""-- SIMULATED WEEKLY COUNTS - NOT REAL CASES. Trains and tests the possible-trends forecast.
-- Made by build_weekly_counts.py. Safe to run again: existing rows are kept.
-- Each line is a barangay, a category and its cases for 152 weeks. Weeks with no cases are not stored.
begin;
insert into public.simulated_datasets (name, kind, file_name, description, row_count)
select {lit(NAME)}, 'weekly_counts', '5_simulated_weekly_counts.sql', 'SIMULATED - NOT REAL CASES. Made by build_weekly_counts.py', {total}
where not exists {ds};

insert into public.simulation_parameters (dataset_id, parameter, value, basis)
select {ds}, v.* from (values
{(','+chr(10)).join('(' + ','.join(map(lit, p)) + ')' for p in PARAMS)}
) v(p, v, b)
on conflict do nothing;

insert into public.simulated_weekly_counts (dataset_id, barangay_psgc10, morbidity_id, year, week, cases)
select {ds}, v.b, v.m, 2024 + (c.n - 1) / 52, 1 + (c.n - 1) % 52, c.cases
from (values
{(','+chr(10)).join(out)}
) v(b, m, counts)
cross join lateral unnest(v.counts::int[]) with ordinality c(cases, n)
where c.cases > 0
on conflict do nothing;
commit;
"""
(OUT / "5_simulated_weekly_counts.sql").write_text(sql, encoding="utf8", newline="\n")
print(total, "rows", len(sql) // 1024, "KB")
