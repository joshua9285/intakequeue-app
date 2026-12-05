"""Makes the SIMULATED RHU visits of 2016 to 2026 (about 110,000), one SQL file a year. NOT REAL PATIENTS.

Run:  python -X utf8 build_simulated_2016_2026.py <folder with IntakeQueue_Final_Datasets.xlsx>
Needs openpyxl. The seed is fixed, so the same visits come out every time.
The older build_simulated_years.py (2020-2026, datasets 100 and 101) is kept as it was.

How a day is made:
1. Each service has an expected number of visits on each day it is open. It is the service's 2024 size (SERVICES)
   spread over its open days, times
   - the year: population growth and use of the RHU (UTILIZATION), and what happened to that service (YEAR_FACTOR),
   - access: community quarantine in Laguna (QUARANTINE), typhoon closures and holidays (CLOSED),
   - the weekday (Mondays are busiest) and the slow ups and downs of each week (noise),
   - for consultations, the illnesses going around: each diagnosis category follows the national weekly series
     of its disease (DOH EDCS, 2017-2023), so the 2019 dengue epidemic and measles outbreak come on the same weeks
     as in the country; years without national weeks use the average season and an assumed level (LEVEL).
   EVENTS add local outbreaks after typhoons and catch-up vaccination drives.
2. The number of visits that day is drawn from a Poisson distribution with that expected number.
3. Each day is played through the stations of the service's route (queue, priority lane, lunch break).
The weekly counts that train the forecast are counted from these visits (7z), so every page agrees.
"""
import collections, csv, datetime as dt, math, pathlib, random, re, statistics, sys
import openpyxl

SRC, OUT = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).parent
DATASET, WEEKLY = 160, 161  # fixed ids, so that the files can point to each other (100 and 101 are 2020-2026)
NAME = "SIMULATED visits, 2016-2026"
WEEKLY_NAME = "SIMULATED weekly counts, 2016-2026"
SEED = 2016
FIRST_DAY, LAST_DAY = dt.date(2016, 1, 1), dt.date(2026, 11, 27)
YEARS = range(FIRST_DAY.year, LAST_DAY.year + 1)
D = dt.date

# Population growth (PSA: 20,859 in 2020, 21,824 in 2024, about 1.1% a year) and slowly more use of the RHU
# (Universal Health Care Act 2019, PhilHealth Konsulta 2021, YAKAP 2025). 2024 = 1.
UTILIZATION = {2016: .87, 2017: .89, 2018: .90, 2019: .93, 2020: .94, 2021: .95, 2022: .96, 2023: .98, 2024: 1.0, 2025: 1.04, 2026: 1.08}

# Community quarantine in Laguna (IATF resolutions): from, to, name, share of the usual visits that still came (assumed).
QUARANTINE = [
    (D(2020, 3, 17), D(2020, 5, 15), "ECQ, all of Luzon", .30),
    (D(2020, 5, 16), D(2020, 5, 31), "MECQ", .50),
    (D(2020, 6, 1), D(2020, 8, 3), "GCQ", .70),
    (D(2020, 8, 4), D(2020, 8, 18), "MECQ, NCR and nearby provinces", .55),
    (D(2020, 8, 19), D(2020, 12, 31), "GCQ", .78),
    (D(2021, 1, 1), D(2021, 3, 28), "GCQ, then NCR Plus bubble", .80),
    (D(2021, 3, 29), D(2021, 4, 11), "ECQ, NCR Plus", .35),
    (D(2021, 4, 12), D(2021, 5, 14), "MECQ, NCR Plus", .55),
    (D(2021, 5, 15), D(2021, 7, 31), "GCQ with heightened restrictions", .72),
    (D(2021, 8, 1), D(2021, 8, 5), "MECQ", .55),
    (D(2021, 8, 6), D(2021, 8, 20), "ECQ (Delta)", .35),
    (D(2021, 8, 21), D(2021, 8, 31), "MECQ", .55),
    (D(2021, 9, 1), D(2021, 10, 31), "GCQ, then Alert Level 3", .70),
    (D(2021, 11, 1), D(2022, 1, 2), "Alert Level 2", .85),
    (D(2022, 1, 3), D(2022, 1, 31), "Alert Level 3 (Omicron)", .68),
    (D(2022, 2, 1), D(2022, 2, 28), "Alert Level 2", .85),
    (D(2022, 3, 1), D(2022, 12, 31), "Alert Level 1", .93),
]
COVID_CARE = (D(2020, 3, 17), D(2022, 2, 28), 1.15)  # triage, PPE and cleaning make each step longer (assumed)
ALWAYS_OPEN = {"S05", "S07", "S08", "S19"}  # prenatal, animal bite, TB, births: kept going, quarantine hits them less

# Days the RHU did not see patients: regular holidays and special days (Proclamations), elections, typhoon closures.
FIXED_HOLIDAYS = {(1, 1), (2, 25), (4, 9), (5, 1), (6, 12), (8, 21), (11, 1), (11, 2), (11, 30), (12, 8), (12, 24), (12, 25), (12, 30), (12, 31)}
ELECTIONS = {D(2016, 5, 9), D(2018, 5, 14), D(2019, 5, 13), D(2022, 5, 9), D(2023, 10, 30), D(2025, 5, 12)}
TYPHOON_CLOSED = {
    D(2019, 12, 3): "Typhoon Tisoy (Kammuri)",
    D(2020, 1, 13): "Taal Volcano eruption, ashfall, work suspended",
    D(2020, 11, 12): "Typhoon Ulysses (Vamco)",
    D(2022, 10, 31): "Severe Tropical Storm Paeng (Nalgae)",
    D(2024, 7, 24): "Typhoon Carina (Gaemi) and southwest monsoon",
    D(2024, 10, 24): "Severe Tropical Storm Kristine (Trami)",
    D(2024, 10, 25): "Severe Tropical Storm Kristine (Trami)",
    D(2025, 7, 22): "Storms Crising, Dante, Emong and southwest monsoon",
    D(2025, 7, 23): "Storms Crising, Dante, Emong and southwest monsoon",
}
NOISE_KEEP, NOISE_SD = 0.8, 0.12
WEEKDAY = {0: 1.20, 1: 1.05, 2: 1.0, 3: .95, 4: .85, 5: 1.0, 6: 1.0}  # Monday busiest (assumed)

MWF, DAILY = (0, 2, 4), (0, 1, 2, 3, 4)
# service: 2024 visits, open weekdays, from, to, ages (low, high, usual), share of women, room, basis
S = collections.namedtuple("S", "size days start end ages women room basis")
SERVICES = {
    "S01": S(3400, DAILY, 8, 16, (0, 88, 34), .56, "doctor", "Assumption: most visits are consultations"),
    "S02": S(1550, (1,), 7.5, 16, (32, 90, 61), .60, "doctor", "FHSIS 2024: 2,738 adults 20-59 risk-assessed (PhilPEN); part is outreach"),
    "S03": S(1000, (2,), 7.5, 12, (0, 1, 0), .49, "nurse", "FHSIS 2024: 404 eligible infants, 159 fully immunized, several visits each"),
    "S04": S(450, (2,), 8.5, 12, (0, 12, 4), .49, "doctor", "Assumption"),
    "S05": S(950, (3,), 7.5, 12, (15, 45, 27), 1, "midwife", "FHSIS 2024: 207 births, 147 with 4 or more check-ups"),
    "S06": S(450, DAILY, 8, 12, (4, 70, 26), .58, "dentist", "Assumption"),
    "S07": S(450, DAILY, 8, 15.5, (2, 80, 26), .47, "nurse", "Assumption"),
    "S08": S(420, DAILY, 8, 15.5, (5, 85, 46), .38, "doctor", "FHSIS 2024: 151 TB cases notified, 69 treated, monthly visits"),
    "S09": S(110, MWF, 13, 16.5, (10, 19, 15), .68, "midwife", "AFHF poster (schedule); size assumed"),
    "S10": S(350, DAILY, 8, 15, (3, 85, 40), .58, "lab", "Assumption"),
    "S11": S(350, DAILY, 8, 15.5, (18, 85, 44), .58, "", "Assumption. Stands for PhilHealth TSeKaP before 2021 and Konsulta 2021-2024"),
    "S12": S(260, DAILY, 15.5, 16.5, (25, 88, 58), .58, "", "Assumption. Stands for medicines under TSeKaP and Konsulta before GAMOT (2025)"),
    "S13": S(90, (1,), 8, 11, (18, 45, 27), .5, "office", "Assumption"),
    "S14": S(380, (1, 2, 3, 4), 13, 15.5, (15, 45, 29), .97, "midwife", "Assumption"),
    "S15": S(90, (4,), 13, 15.5, (25, 60, 38), 1, "midwife", "Assumption"),
    "S16": S(70, (4,), 13, 15, (15, 42, 27), 1, "midwife", "Assumption"),
    "S17": S(220, DAILY, 8, 15.5, (18, 65, 35), .45, "office", "Assumption"),
    "S18": S(380, DAILY, 8, 15.5, (18, 88, 52), .58, "", "Assumption"),
    "S19": S(60, (0, 1, 2, 3, 4, 5, 6), 6, 20, (15, 43, 27), 1, "midwife", "Assumption: most births are in hospitals"),
    "S20": S(160, MWF, 13, 16.5, (10, 19, 15), .55, "nurse", "AFHF poster (schedule); size assumed"),
    "S21": S(70, MWF, 13, 16, (10, 19, 16), .6, "nurse", "AFHF poster (schedule); size assumed"),
    "S22": S(110, MWF, 13, 16.5, (10, 19, 13), .55, "nurse", "AFHF poster (schedule); size assumed"),
    "S23": S(90, MWF, 13, 16.5, (10, 19, 14), .75, "nurse", "AFHF poster (schedule); size assumed"),
    "S24": S(90, MWF, 13, 16.5, (10, 19, 17), .75, "midwife", "AFHF poster (schedule); size assumed"),
}


def years(default=1.0, **by_year):
    """A factor for each year: years(1, y2020=.5) means 1 every year but .5 in 2020."""
    return {y: by_year.get(f"y{y}", default) for y in YEARS}


ADOLESCENT = years(1, y2016=.80, y2017=.85, y2018=.90, y2019=.95, y2020=.35, y2021=.40, y2022=.70, y2023=.95)
# What happened to a service, on top of UTILIZATION. Basis in YEAR_BASIS.
YEAR_FACTOR = {
    "S02": years(1, y2016=.84, y2017=.87, y2018=.90, y2019=.94, y2020=.88, y2021=.92, y2022=.95, y2023=.98, y2025=1.03, y2026=1.05),
    "S03": years(1, y2016=.95, y2017=1.0, y2018=.86, y2019=1.05, y2020=.85, y2021=.92, y2022=.95, y2025=.98, y2026=.96),
    "S04": years(1, y2020=.55, y2021=.60, y2022=.85),
    "S05": years(1, y2016=1.10, y2017=1.08, y2018=1.06, y2019=1.06, y2020=1.03, y2021=.92, y2022=.96, y2023=.98, y2025=.98, y2026=.96),
    "S06": years(1, y2016=.95, y2017=.95, y2018=.95, y2019=.95, y2020=.25, y2021=.40, y2022=.80),
    "S07": years(1, y2016=.80, y2017=.84, y2018=.88, y2019=.92, y2020=.88, y2021=.92, y2022=.95, y2023=.98, y2025=1.03, y2026=1.06),
    "S08": years(1, y2016=.92, y2017=.95, y2018=.98, y2019=1.0, y2020=.70, y2021=.80, y2022=.95, y2023=1.05, y2026=.98),
    "S09": ADOLESCENT,
    "S10": years(1, y2020=.70, y2021=.75, y2022=.90),
    "S11": years(1, y2016=.55, y2017=.55, y2018=.55, y2019=.60, y2020=.45, y2021=.75, y2022=.90, y2023=.95, y2025=1.70, y2026=1.25),
    "S12": years(1, y2016=.45, y2017=.45, y2018=.45, y2019=.48, y2020=.50, y2021=.55, y2022=.75, y2023=.90, y2025=1.60, y2026=2.00),
    "S13": years(1, y2020=.45, y2021=.60, y2022=.90),
    "S14": years(1, y2016=.90, y2017=.93, y2018=.97, y2020=.85, y2021=.90),
    "S15": years(1, y2020=.50, y2021=.65, y2022=.90),
    "S16": years(1, y2016=.85, y2017=.90, y2018=.95, y2020=.65, y2021=.75),
    "S17": years(1, y2020=.70, y2021=.80, y2022=.95),
    "S18": years(1, y2020=.90, y2021=.95),
    "S19": years(1, y2016=1.10, y2017=1.08, y2018=1.06, y2019=1.06, y2020=1.03, y2021=.92, y2022=.96, y2023=.98, y2025=.98, y2026=.96),
    **{s: ADOLESCENT for s in ("S20", "S21", "S22", "S23", "S24")},
}
YEAR_BASIS = {
    "S02": "Assumption: more adults screened for NCD each year (PhilPEN), fewer in 2020",
    "S03": "DOH Annual Reports: fully immunized children 70% (2016, vaccine stock-out), 67%, 66% (2018, after the Dengvaxia issue), 69% (2019)",
    "S05": "DOH Annual Reports (4 or more prenatal visits 55% to 58%, 2016-2019) and PSA registered births falling 2016-2021",
    "S06": "Assumption: dental work that makes aerosols was put off in 2020-2021",
    "S07": "DOH Annual Report 2017 (775,951 given rabies shots); animal bites rose each year (assumption for the size)",
    "S08": "Assumption: TB notifications fell in 2020 during COVID-19 and recovered by 2023",
    "S11": "Assumption: PhilHealth TSeKaP before 2021, Konsulta 2021-2024, YAKAP registration drive in 2025",
    "S12": "Assumption: medicines under TSeKaP and Konsulta were few; PhilHealth GAMOT from 2025",
    "S14": "DOH Annual Report 2018: modern contraceptive use of married women 53% (2017) to 57% (2018)",
    "S19": "Same trend as S05 (births)",
    "S09": "Assumption: schools closed 2020-2021, face-to-face classes back from November 2022. Same for S20-S24",
}
for s in ("S04", "S10", "S13", "S15", "S16", "S17", "S18"):
    YEAR_BASIS[s] = "Assumption: fewer visits in 2020-2021 (COVID-19)"

# Diagnosis categories of a service: share (assumed), national series for season and level, ages. Names are FHSIS.
ILI, ABD, TYPH, LEPTO, DENGUE = "Influenza-Like Illness (ILI)", "Acute Bloody Diarrhea", "Typhoid Fever", "Leptospirosis", "Dengue"
MEASLES, PERTUSSIS = "Measles", "Pertussis"
SERIES = (ILI, ABD, TYPH, LEPTO, DENGUE, MEASLES, PERTUSSIS)
DIAGNOSES = {
    "S01": [
        ("Acute Respiratory Infection (>5 years old)", .26, ILI, (6, 88)), ("Acute Respiratory Infection (<5 years old)", .12, ILI, (0, 4)),
        ("Influenza-Like Illness", .10, ILI, (0, 88)), ("Acute Watery Diarrhea", .08, ABD, (0, 80)), ("Acute Bloody Diarrhea", .02, ABD, (0, 80)),
        ("Skin Diseases", .10, None, (0, 85)), ("Urinary Tract Infection", .08, None, (12, 85)), ("Hypertension", .07, None, (35, 88)),
        ("Pneumonia", .04, ILI, (0, 88)), ("Bronchitis", .04, ILI, (3, 88)), ("Fever of Unknown Origin", .03, DENGUE, (0, 70)),
        ("Acute Hemorrhagic Fever", .025, DENGUE, (2, 60)), ("Typhoid and Paratyphoid Fever", .015, TYPH, (4, 65)),
        ("Leptospirosis", .004, LEPTO, (12, 65)), ("Viral hepatitis", .005, None, (8, 65)),
        ("Measles", .0006, MEASLES, (1, 35)), ("Whooping Cough", .0004, PERTUSSIS, (0, 12)),
    ],
    "S02": [("Hypertension", .88, None, (32, 90)), ("Diseases of the Heart", .08, None, (40, 90)), ("Chronic Obstructive Pulmonary Disease", .04, None, (40, 90))],
    "S04": [
        ("Acute Respiratory Infection (<5 years old)", .38, ILI, (0, 4)), ("Acute Respiratory Infection (>5 years old)", .16, ILI, (6, 12)),
        ("Acute Watery Diarrhea", .14, ABD, (0, 12)), ("Pneumonia", .09, ILI, (0, 12)), ("Skin Diseases", .13, None, (0, 12)),
        ("Fever of Unknown Origin", .05, DENGUE, (1, 12)), ("Acute Hemorrhagic Fever", .03, DENGUE, (3, 12)),
        ("Measles", .0025, MEASLES, (0, 12)), ("Whooping Cough", .002, PERTUSSIS, (0, 6)),
    ],
    "S07": [("Animal Bites", 1, None, (2, 80))],
    "S08": [("Tuberculosis (all forms)", 1, None, (5, 85))],
}
# One small town does not follow every national swing: local = (national / national 2023 mean) ** SOFTEN.
# Outbreak illnesses follow more closely: an epidemic hits a town hard or not at all.
SOFTEN = {DENGUE: .8, MEASLES: .8, PERTUSSIS: .8}  # others 0.6
# Level compared with 2023, for years without national weekly figures (assumed, guided by DOH reports and news).
LEVEL = {
    DENGUE: {2016: 1.20, 2024: 1.75, 2025: 1.50, 2026: .75},
    ILI: {2016: .75, 2024: 1.0, 2025: 1.08, 2026: 1.0},
    ABD: {2016: 1.6, 2024: 1.0, 2025: 1.0, 2026: .95},
    TYPH: {2016: 1.15, 2024: 1.0, 2025: 1.0, 2026: .95},
    LEPTO: {2016: .60, 2024: 1.20, 2025: 1.55, 2026: 1.9},
    MEASLES: {2016: .20, 2024: 1.3, 2025: 1.0, 2026: .7},
    PERTUSSIS: {2016: .15, 2024: 6.0, 2025: .6, 2026: .5},
}
LEVEL_BASIS = {
    DENGUE: "2016 a high dengue year (assumed); DOH: 340,860 cases by 16 Nov 2024 (+81% nationally, assumed a little less here), early 2025 surge (43,732 by 15 Feb), 2026 46% lower than 2025",
    LEPTO: "DOH: 7,234 cases by Nov 2024 (+19%), surge after the July 2025 storms, more again in 2026",
    PERTUSSIS: "Pertussis outbreak early 2024 (assumed level)",
}
# Local events, on top of the national curves: from, to, categories (or service), multiplier, what happened.
AFTER_FLOOD = ("Leptospirosis", "Acute Watery Diarrhea", "Skin Diseases")
EVENTS = [
    (D(2016, 12, 27), D(2017, 1, 29), AFTER_FLOOD, (3.0, 1.3, 1.3), "Typhoon Nina (Nock-ten), 25-26 Dec 2016"),
    (D(2018, 8, 13), D(2018, 9, 16), AFTER_FLOOD, (2.0, 1.2, 1.2), "Southwest monsoon floods around Laguna de Bay, Aug 2018"),
    (D(2019, 6, 3), D(2019, 9, 29), ("Fever of Unknown Origin", "Acute Hemorrhagic Fever"), (1.25, 1.25), "National dengue epidemic (declared 6 Aug 2019); CALABARZON among the hardest-hit regions"),
    (D(2019, 2, 11), D(2019, 3, 31), ("S03",), (1.8,), "Measles outbreak immunization response (DOH Annual Report 2019)"),
    (D(2020, 1, 13), D(2020, 2, 2), ("Acute Respiratory Infection (>5 years old)", "Acute Respiratory Infection (<5 years old)", "Bronchitis"), (1.25,) * 3, "Taal Volcano ashfall, Jan 2020"),
    (D(2020, 11, 16), D(2020, 12, 13), AFTER_FLOOD, (3.0, 1.3, 1.3), "Typhoons Rolly and Ulysses, Nov 2020"),
    (D(2022, 11, 7), D(2022, 12, 4), AFTER_FLOOD, (2.5, 1.3, 1.2), "Severe Tropical Storm Paeng, Oct 2022"),
    (D(2023, 5, 2), D(2023, 5, 31), ("S03",), (1.6,), "Chikiting Ligtas measles-rubella and polio catch-up, May 2023"),
    (D(2024, 7, 29), D(2024, 8, 25), AFTER_FLOOD, (2.0, 1.2, 1.2), "Typhoon Carina and southwest monsoon, Jul 2024"),
    (D(2024, 11, 4), D(2024, 12, 1), AFTER_FLOOD, (3.0, 1.3, 1.3), "Severe Tropical Storm Kristine, Oct 2024"),
    (D(2025, 1, 6), D(2025, 3, 2), ("Fever of Unknown Origin", "Acute Hemorrhagic Fever"), (1.5, 1.5), "Early dengue surge, Jan-Feb 2025 (DOH)"),
    (D(2025, 7, 28), D(2025, 8, 24), AFTER_FLOOD, (3.5, 1.3, 1.3), "Storms Crising, Dante, Emong, Jul 2025"),
]
SERVERS = {("ST1", ""): 1, ("ST2", ""): 1, ("ST4", ""): 1, ("ST3", "doctor"): 2, ("ST3", "nurse"): 1, ("ST3", "midwife"): 1, ("ST3", "dentist"): 1, ("ST3", "lab"): 1, ("ST3", "office"): 1}
SHARE_OUTSIDE, SHARE_PWD, SHARE_PHARMACY, WALK = .05, .03, .70, 1.0
# Appointments made ahead: few before the pandemic (phone or Facebook), more when crowds were limited, then online.
ONLINE = years(.20, y2016=.03, y2017=.03, y2018=.04, y2019=.05, y2020=.12, y2021=.15, y2022=.13)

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
p20, p24, label = heads.index("pop_2020"), heads.index("pop_2024"), heads.index("barangay_name")
places = [(str(r[0]), r[p20], r[p24], r[label]) for r in rows("ref_barangay")[1:] if len(str(r[0])) == 10 and r[p24]]
assert len(places) == 23
places.append(("0000000000", 0, 0, "Outside Luisiana"))
morbidity = {r[2]: r[0] for r in rows("ref_morbidity_fhsis42")[1:]}


def population(year):
    """Each barangay's people in a year, carried back and forward from the 2020 and 2024 counts."""
    return [b20 * (b24 / b20) ** ((year - 2020) / 4) if b20 else 0 for _, b20, b24, _ in places]


# National weekly series (DOH EDCS via Mendeley, 2017-2023).
national = collections.defaultdict(dict)
for y, w, disease, cases, *_ in rows("ts_disease_weekly_ph")[1:]:
    if cases is not None and cases >= 0:
        national[disease][y, w] = cases
NATIONAL_YEARS = range(2017, 2024)
ref = {d: statistics.mean(c for (y, _), c in national[d].items() if y == 2023) for d in SERIES}


def average_season(disease):
    """52 numbers that average 1: the usual shape of the year."""
    per_week = collections.defaultdict(list)
    for y in (2017, 2018, 2019, 2022, 2023):
        year = {w: c for (yy, w), c in national[disease].items() if yy == y and w <= 52}
        if not year or not statistics.mean(year.values()):
            continue
        for w, c in year.items():
            per_week[w].append(c / statistics.mean(year.values()))
    raw = [statistics.mean(per_week[w]) if per_week[w] else 1.0 for w in range(1, 53)]
    smooth = [statistics.mean(raw[(i + d) % 52] for d in range(-2, 3)) for i in range(52)]
    return [v / statistics.mean(smooth) for v in smooth]


SEASON = {d: average_season(d) for d in SERIES}


def weekly_curve(disease):
    """(iso year, week) -> how much of the disease is going around, softened. Real weeks where the series has them."""
    raw = {}
    for y in YEARS:
        for w in range(1, D(y, 12, 28).isocalendar()[1] + 1):
            got = national[disease].get((y, min(w, 52))) if y in NATIONAL_YEARS else None
            raw[y, w] = got / ref[disease] if got is not None else LEVEL[disease].get(y, 1.0) * SEASON[disease][min(w, 52) - 1]
    keys = sorted(raw)
    out = {}
    for i, k in enumerate(keys):  # 3-week moving average, so one late report does not make a spike
        near = [raw[keys[j]] for j in range(max(0, i - 1), min(len(keys), i + 2))]
        out[k] = max(statistics.mean(near), 0.02) ** SOFTEN.get(disease, .6)
    return out


CURVE = {d: weekly_curve(d) for d in SERIES}
first = FIRST_DAY - dt.timedelta(FIRST_DAY.weekday())  # Monday 28 Dec 2015


def week_no(day):
    return (day - first).days // 7


WEEKS = week_no(LAST_DAY) + 1
noise = {}
for name in sorted({d[0] for v in DIAGNOSES.values() for d in v} | set(SERVICES)):
    v, out = 0.0, []
    for _ in range(WEEKS):
        v = NOISE_KEEP * v + rng.gauss(0, NOISE_SD)
        out.append(math.exp(v))
    noise[name] = out


def event_factor(key, day):
    f = 1.0
    for start, end, keys, factors, _ in EVENTS:
        if start <= day <= end and key in keys:
            f *= factors[keys.index(key)]
    return f


def curve(series, day):
    if series is None:
        return 1.0
    y, w, _ = day.isocalendar()
    return CURVE[series][y, w]


def weight(diagnosis, day):
    name, share, series, _ = diagnosis
    return share * curve(series, day) * noise[name][week_no(day)] * event_factor(name, day)


def holiday(day):
    if (day.month, day.day) in FIXED_HOLIDAYS or day in ELECTIONS or day in TYPHOON_CLOSED:
        return True
    easter = easter_sunday(day.year)  # Holy Week: Maundy Thursday, Good Friday, Black Saturday
    if day in (easter - dt.timedelta(3), easter - dt.timedelta(2), easter - dt.timedelta(1)):
        return True
    last_monday_aug = max(D(day.year, 8, x) for x in range(25, 32) if D(day.year, 8, x).weekday() == 0)
    return day == last_monday_aug  # National Heroes Day


def easter_sunday(y):
    a, b, c = y % 19, y // 100, y % 100
    d, e = divmod(b, 4)
    f = (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i, k = divmod(c, 4)
    l = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * l) // 451
    month, day = divmod(h + l - 7 * m + 114, 31)
    return D(y, month, day + 1)


def access(service, day):
    """Share of the usual visits that came, from quarantine and the season (assumptions)."""
    f = 1.0
    for start, end, _, share in QUARANTINE:
        if start <= day <= end:
            f = share ** .3 if service in ALWAYS_OPEN else share
    if service != "S19":
        if (day.month, day.day) >= (12, 16) or (day.month == 1 and day.day <= 6):
            f *= .8  # Christmas season
        if day - dt.timedelta(1) in TYPHOON_CLOSED or (day.weekday() == 0 and day - dt.timedelta(3) in TYPHOON_CLOSED):
            f *= 1.25  # the patients of the closed day come back
    if service == "S17":
        f *= 1.7 if day.month == 1 else 1.3 if day.month in (5, 6) else 1.0  # business permits, school and work papers
    if service in ("S09", "S20", "S21", "S22", "S23", "S24"):
        summer = (6, 7) if day.year in (2023, 2024) else (4, 5)  # school break (DepEd calendar)
        f *= .6 if day.month in summer and day.year not in (2020, 2021, 2022) else 1.0
    return f


def open_days(service, year):
    s, day = SERVICES[service], max(FIRST_DAY, D(year, 1, 1))
    while day.year == year and day <= LAST_DAY:
        if day.weekday() in s.days and (service == "S19" or not holiday(day)):
            yield day
        day += dt.timedelta(1)


def raw_rate(service, day):
    """Expected visits on the day, before the 2024 size is applied."""
    if service in DIAGNOSES:
        demand = sum(weight(d, day) for d in DIAGNOSES[service])
    else:
        demand = noise[service][week_no(day)] * event_factor(service, day)
    if service == "S10":  # blood counts for dengue: more lab work in dengue weeks
        demand *= .75 + .25 * curve(DENGUE, day)
    return demand * access(service, day) * WEEKDAY[day.weekday()] * UTILIZATION[day.year] * YEAR_FACTOR.get(service, {}).get(day.year, 1.0)


# 2024 size: spread each service's 2024 visits over its 2024 open days.
scale = {s: SERVICES[s].size / sum(raw_rate(s, d) for d in open_days(s, 2024)) for s in SERVICES}


def poisson(lam):
    if lam > 30:
        return max(0, round(rng.gauss(lam, math.sqrt(lam))))
    k, p, limit = 0, 1.0, math.exp(-lam)
    while True:
        p *= rng.random()
        if p <= limit:
            return k
        k += 1


# Where patients live: population, a fixed lean for each service or category, and for illnesses that come in outbreaks
# a new lean every year, so the hot spots move.
OUTBREAKS = {"Fever of Unknown Origin", "Acute Hemorrhagic Fever", "Leptospirosis", "Acute Watery Diarrhea", "Acute Bloody Diarrhea",
             "Typhoid and Paratyphoid Fever", "Measles", "Whooping Cough"}
lean = {k: [math.exp(rng.gauss(0, 0.22)) for _ in places] for k in [*SERVICES, *morbidity]}
yearly_lean = {(k, y): [math.exp(rng.gauss(0, 0.45)) for _ in places] for k in sorted(OUTBREAKS) for y in YEARS}
people_by_year = {y: population(y) for y in YEARS}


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
    key = diagnosis[0] if diagnosis else service
    factor = [p * a * (yearly_lean[key, day.year][i] if key in OUTBREAKS else 1) for i, (p, a) in enumerate(zip(people_by_year[day.year], lean[key]))]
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
        "place": place, "online": service != "S19" and rng.random() < ONLINE[day.year],
        "pharmacy": any(o for _, o, _ in route[service]) and rng.random() < SHARE_PHARMACY, "arrival": round(at * 60, 1),
    }


def play(people, day):
    """Takes one day's patients through their stations. Times are minutes after midnight, to 0.1."""
    slower = COVID_CARE[2] if COVID_CARE[0] <= day <= COVID_CARE[1] else 1.0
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
                minutes = dict(p["todo"])[station] * slower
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
LETTERS = "abcdefghijk"
header = "-- SIMULATED DATA - NOT REAL PATIENTS. Made by build_simulated_2016_2026.py. Safe to run again: existing rows are kept.\n"
totals, per_service, per_category, waits, table = {}, collections.Counter(), collections.Counter(), collections.defaultdict(list), []
weekly = collections.defaultdict(lambda: [0] * WEEKS)
for year in YEARS:
    by_day = collections.defaultdict(list)
    for s in SERVICES:
        for day in open_days(s, year):
            for _ in range(poisson(scale[s] * raw_rate(s, day))):
                by_day[day].append(patient(s, day))
    lines, count = [], 0
    for day in sorted(by_day):
        people = sorted(play(by_day[day], day), key=lambda p: p["arrival"])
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
                per_category[year, p["morbidity"]] += 1
            waits[year].append(wait)
            per_service[year, p["service"]] += 1
            table.append([f"Q-{day:%Y%m%d}-{n:03d}", day, day.strftime("%A"), names[p["service"]], p["morbidity"], places[p["place"]][3], "F" if p["women"] else "M", p["age"], p["priority"],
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
  select (array[{','.join(lit(c) for c, _, _, _ in places)}])[i + 1] as code, i from generate_series(0, 23) i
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
    path = OUT / f"7{LETTERS[year - FIRST_DAY.year]}_simulated_{year}.sql"
    path.write_text(sql, encoding="utf8", newline="\n")
    print(path.name, count, "visits", round(len(sql) / 1024), "KB", "mean wait", round(statistics.mean(waits[year]), 1), "max", max(waits[year]))

total = sum(totals.values())
params = [
    ("seed", SEED, "Fixed, so the dataset can be made again"),
    ("first_day", FIRST_DAY, "First simulated day"),
    ("last_day", LAST_DAY, "2026 is not a whole year"),
    *((f"visits_{y}", n, "Counted from the simulated days") for y, n in totals.items()),
    *((f"size_2024: {s} {names[s]}", v.size, v.basis) for s, v in SERVICES.items()),
    *((f"utilization_{y}", f, "PSA population 2020 and 2024 (about 1.1% a year) and more use of the RHU after UHC (assumption)") for y, f in UTILIZATION.items()),
    *((f"year_factor: {s}", ", ".join(f"{y} {f:g}" for y, f in v.items() if f != 1), YEAR_BASIS.get(s, "Assumption")) for s, v in YEAR_FACTOR.items()),
    *((f"quarantine: {a:%d %b %Y} to {b:%d %b %Y}", f"{n}, {round(share * 100)}% of visits", "IATF resolutions for Laguna; share of visits assumed. Prenatal, animal bite, TB and births less affected") for a, b, n, share in QUARANTINE),
    ("covid_care", f"Each step {round((COVID_CARE[2] - 1) * 100)}% longer, {COVID_CARE[0]} to {COVID_CARE[1]}", "Assumption: triage, PPE and cleaning"),
    *((f"closed: {d}", n, "Typhoon or ashfall: classes and government work suspended") for d, n in TYPHOON_CLOSED.items()),
    ("holidays", "Regular and special holidays, Holy Week, National Heroes Day, election days", "Official Gazette proclamations; fixed list in the script"),
    *((f"event: {a} to {b}", f"{', '.join(k)} x {', '.join(f'{x:g}' for x in f)}", n) for a, b, k, f, n in EVENTS),
    *((f"diagnosis: {s} {d}", share, f"Share assumed. Follows: {series or 'no season'}" + (" (national weekly series 2017-2023, softened; other years assumed level)" if series else "")) for s, v in DIAGNOSES.items() for d, share, series, _ in v),
    *((f"level: {d}", ", ".join(f"{y} {f:g}" for y, f in LEVEL[d].items()), LEVEL_BASIS.get(d, "Assumption, compared with 2023")) for d in SERIES),
    ("soften", "0.6; dengue, measles, pertussis 0.8", "Local level = (national / national 2023 mean) ^ soften; one small town does not follow every national swing"),
    ("weekday", "Mon 1.2, Tue 1.05, Wed 1, Thu 0.95, Fri 0.85", "Assumption: Mondays are busiest"),
    ("barangay", "population of the year x lean (sd 0.22) x yearly lean for outbreak illnesses (sd 0.45); 5% outside", "Population: ref_barangay (PSA 2020, 2024). Rest: assumption"),
    ("open_days", "Posted service days; closed on holidays and typhoon days", "services.schedule_note; not yet confirmed by the RHU"),
    ("minutes", "Route minutes x 0.5 to 1.5", "service_stations.expected_minutes"),
    ("servers", ", ".join(f"{a} {b} {n}".replace("  ", " ") for (a, b), n in SERVERS.items()), "Assumption"),
    ("priority", "Seniors, PWD and pregnant first", "RA 9994, RA 10754; order assumed"),
    ("appointments", ", ".join(f"{y} {round(v * 100)}%" for y, v in ONLINE.items()), "Zhang et al. (2014): 17% used web booking; the years before are an assumption"),
    ("needs_pharmacy", SHARE_PHARMACY, "Assumption"),
    ("weekly_noise", f"AR(1), keeps {NOISE_KEEP}, sd {NOISE_SD}", "Assumption"),
]
(OUT / "7_0_start_simulated_2016_2026.sql").write_text(header + f"""-- Run first, after the migration 20261203120000_simulated_years.sql. Then 7a to 7k, then 7z.
begin;
insert into public.simulated_datasets (id, name, kind, file_name, description, row_count, is_active) overriding system value values
  ({DATASET}, {lit(NAME)}, 'visits', '7a to 7k', 'SIMULATED - NOT REAL PATIENTS. Made by build_simulated_2016_2026.py', {total}, false)
on conflict do nothing;
insert into public.simulation_parameters (dataset_id, parameter, value, basis) values
{(',' + chr(10)).join(f"({DATASET}," + ','.join(map(lit, p)) + ')' for p in params)}
on conflict do nothing;
commit;
""", encoding="utf8", newline="\n")
(OUT / "7z_finish_simulated_2016_2026.sql").write_text(header + f"""-- Run last. Counts the weekly cases from the visits, shows the new datasets and hides the 2020-2026 ones (nothing is deleted).
begin;
do $$ begin
  if (select count(*) from public.simulated_visits where dataset_id = {DATASET}) <> {total} then
    raise exception 'Some years are missing: % of {total} visits. Run 7a to 7k first.', (select count(*) from public.simulated_visits where dataset_id = {DATASET});
  end if;
end $$;
insert into public.simulated_datasets (id, name, kind, file_name, description, is_active, counted_from) overriding system value values
  ({WEEKLY}, {lit(WEEKLY_NAME)}, 'weekly_counts', '7z', 'SIMULATED - NOT REAL CASES. Counted from dataset {DATASET}', false, {DATASET})
on conflict do nothing;
insert into public.simulated_weekly_counts (dataset_id, barangay_psgc10, morbidity_id, year, week, cases)
select {WEEKLY}, barangay_psgc10, morbidity_id, extract(isoyear from visit_date), extract(week from visit_date), count(*)
  from public.simulated_visits where dataset_id = {DATASET} and morbidity_id is not null group by 2, 3, 4, 5
on conflict do nothing;
update public.simulated_datasets set row_count = (select count(*) from public.simulated_weekly_counts where dataset_id = {WEEKLY}) where id = {WEEKLY};
update public.simulated_datasets set is_active = id in ({DATASET}, {WEEKLY})
 where name in ({lit(NAME)}, {lit(WEEKLY_NAME)}, 'SIMULATED visits, 2020-2026', 'SIMULATED weekly counts, 2020-2026');
select setval(pg_get_serial_sequence('public.simulated_datasets', 'id'), (select max(id) from public.simulated_datasets));
commit;
analyze public.simulated_visits;
""", encoding="utf8", newline="\n")
with open(SRC / "IntakeQueue_SIMULATED_visits_2016_2026.csv", "w", newline="", encoding="utf-8-sig") as f:
    w = csv.writer(f)
    w.writerow(["ticket_no", "visit_date", "weekday", "service", "morbidity_id", "barangay", "sex", "age_years", "priority_group", "booking_type", "total_wait_min", "time_in_rhu_min"])
    w.writerows(table)
label_of = {v: k for k, v in morbidity.items()}
(OUT / "weekly_counts_2016_2026.txt").write_text(
    f"# SIMULATED. Cases each ISO week from {first:%d %b %Y}, one line a category and barangay. Same numbers as 7z.\n"
    + "\n".join(f"{label_of[m]}|{b}|{','.join(map(str, c))}" for (m, b), c in sorted(weekly.items())) + "\n", encoding="utf8", newline="\n")
print("total", total)
for s in SERVICES:
    print(s, [per_service[y, s] for y in YEARS])
for m in sorted({m for _, m in per_category}):
    print(m, label_of[m][:28].ljust(28), [per_category[y, m] for y in YEARS])
