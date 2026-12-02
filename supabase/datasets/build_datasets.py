"""Turns the thesis workbooks into SQL files for the Supabase SQL Editor.

Run:  python build_datasets.py <folder with the workbooks and luisiana_barangays.geojson>
Needs openpyxl. Safe to run the SQL again: existing rows are kept.
Not imported, on purpose: ref_service (replaced by the 24 services of samples/1_setup.sql),
calculators (formulas), daily_summary and barangay_map_counts (computed by views).
"""
import json, pathlib, sys, datetime as dt
import openpyxl

SRC, OUT = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).parent
final = openpyxl.load_workbook(SRC / "IntakeQueue_Final_Datasets.xlsx", data_only=True)
sim = openpyxl.load_workbook(SRC / "IntakeQueue_SIMULATED_Test_Data.xlsx", data_only=True)
SIM_NAME = "SIMULATED visits (520 visits, 2 to 27 Nov 2026)"


def rows(book, sheet):
    """(headers, rows) of a sheet: title in row 1, headers in row 4."""
    it = list(book[sheet].iter_rows(min_row=4, values_only=True))
    heads = [str(h).strip() for h in it[0] if h is not None]
    body = [r[: len(heads)] for r in it[1:]]
    return heads, [r for r in body if r[0] is not None and any(v is not None for v in r[1:])]


def lit(v):
    if v is None or v == "":
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return str(int(v)) if v.is_integer() else repr(round(v, 6))
    if isinstance(v, int):
        return str(v)
    if isinstance(v, dt.datetime):
        v = v.date().isoformat()
    elif isinstance(v, dt.time):
        v = v.strftime("%H:%M")
    return "'" + str(v).replace("'", "''") + "'"


def values(data):
    return ",\n".join("(" + ",".join(lit(v) for v in r) + ")" for r in data)


def insert(table, cols, data):
    return f"insert into public.{table} ({', '.join(cols)}) values\n{values(data)}\non conflict do nothing;\n"


def text(v):
    """Codes keep their digits as text."""
    return None if v is None else str(v)


def save(name, title, parts):
    body = f"-- {title}\n-- Made by build_datasets.py. Safe to run again: existing rows are kept.\nbegin;\n" + "\n".join(parts) + "commit;\n"
    (OUT / name).write_text(body, encoding="utf8", newline="\n")
    print(name, round(len(body.encode()) / 1024), "KB")


# 1. Small reference tables
parts = []
heads, data = rows(final, "ref_barangay")
geo = {f["properties"]["psgc10"]: f["geometry"] for f in json.loads((SRC / "luisiana_barangays.geojson").read_text(encoding="utf8"))["features"]}


def rounded(x):
    return [rounded(i) for i in x] if isinstance(x, list) else round(x, 6)


known = {str(r[0]): r for r in data if len(str(r[0])) == 10}
shapes = [(k, known[k][3] if k in known else None, json.dumps({"type": g["type"], "coordinates": rounded(g["coordinates"])}, separators=(",", ":"))) for k, g in geo.items()]
parts.append(
    "-- Barangays exist already (seed.sql); this adds the urban/rural code and the boundaries.\n"
    "update public.ref_barangay b set urban_rural = coalesce(b.urban_rural, v.ur), boundary_geojson = coalesce(b.boundary_geojson, v.g::jsonb)\n"
    f"from (values\n{values(shapes)}\n) v(code, ur, g)\nwhere b.psgc10 = v.code and (b.urban_rural is null or b.boundary_geojson is null);\n"
)
heads, data = rows(final, "ref_facility")
parts.append(insert("ref_facility", heads, [[text(v) for v in r] for r in data]))
heads, data = rows(final, "ref_morbidity_fhsis42")
parts.append(insert("ref_morbidity_fhsis42", heads, data))
heads, data = rows(final, "fhsis_2024_luisiana")
parts.append(insert("fhsis_2024_luisiana", ["fhsis_2024_table", "indicator", "luisiana_count", "luisiana_base", "luisiana_rate", "laguna_count", "laguna_base", "laguna_rate"], data))
heads, data = rows(final, "sources")
parts.append(insert("ref_data_source", ["sheet_or_file", "source_citation", "reference_file", "grade"], data))
heads, data = rows(final, "ts_dengue_weekly_ph")
parts.append(insert("ts_dengue_weekly_ph", heads, data))
heads, data = rows(final, "ref_cvd_risk_sea")
# The key is the other columns joined, so the database joins them instead of the file repeating them.
assert all(r[0] == "|".join(str(r[i]) for i in (1, 2, 3, 4, 5, 6, 8)) for r in data), data[0]
parts.append(
    "insert into public.ref_cvd_risk_sea\nselect concat_ws('|', chart, diabetes, sex, smoking, age_band, sbp, band), v.* from (values\n"
    + values([r[1:] for r in data])
    + "\n) v(chart, diabetes, sex, smoking, age_band, sbp, third_factor, band, risk, who_level, rhu_band)\non conflict do nothing;\n"
)
save("1_reference_data.sql", "Final datasets 1 of 3: barangay shapes, facility, diagnosis list, FHSIS, dengue, CVD risk charts, sources.", parts)

# 2. WHO growth tables
parts = []
for sheet, col in [("ref_who_wfa_lms", "age_days"), ("ref_who_lhfa_lms", "age_days"), ("ref_who_wfl_lms", "length_cm"), ("ref_who_wfh_lms", "height_cm")]:
    heads, data = rows(final, sheet)
    fmt = "v.x::text" if col == "age_days" else "to_char(v.x, 'FM990.0')"
    for r in data:
        assert r[0] == f"{r[1]}|{r[3] if col == 'age_days' else format(float(r[3]), '.1f')}", r
    extra = ", v.lh" if len(heads) == 8 else ""
    cols = "sex, x, l, m, s" + (", lh" if extra else "")
    parts.append(
        f"insert into public.{sheet}\nselect v.sex || '|' || {fmt}, v.sex, case v.sex when 1 then 'Male' else 'Female' end, v.x, v.l, v.m, v.s{extra} from (values\n"
        + values([(r[1], r[3], *r[4:]) for r in data])
        + f"\n) v({cols})\non conflict do nothing;\n"
    )
save("2_who_growth.sql", "Final datasets 2 of 3: WHO growth standards.", parts)

# 3. National weekly diseases
heads, data = rows(final, "ts_disease_weekly_ph")
sources = list(dict.fromkeys(r[4] for r in data))
diseases = list(dict.fromkeys(r[2] for r in data))
parts = [
    "insert into public.ts_disease_weekly_ph (year, week, disease, cases, source)\n"
    "select v.y, v.w, d.name, v.c, s.name from (values\n"
    + values([(r[0], r[1], diseases.index(r[2]), r[3], sources.index(r[4])) for r in data])
    + f"\n) v(y, w, d, c, s)\njoin (values\n{values(list(enumerate(diseases)))}\n) d(id, name) on d.id = v.d\n"
    + f"join (values\n{values(list(enumerate(sources)))}\n) s(id, name) on s.id = v.s\non conflict do nothing;\n"
]
save("3_weekly_diseases.sql", "Final datasets 3 of 3: national weekly disease cases (not Luisiana data).", parts)

# 4. Simulated visits
ds = f"(select id from public.simulated_datasets where name = {lit(SIM_NAME)})"
heads, data = rows(sim, "parameters")
params = [(text(r[0]), text(r[1].date() if isinstance(r[1], dt.datetime) else r[1]), text(r[2])) for r in data]
heads, data = rows(sim, "visits")
heads = [h.lower() for h in heads]
types = {h: "time" for h in heads if h.endswith(("_start", "_end")) or h == "arrival"}
types |= {h: "numeric" for h in heads if h.endswith("_min")}
types |= {"visit_date": "date", "sex": "public.sex"}
parts = [
    "insert into public.simulated_datasets (name, kind, file_name, description, row_count)\n"
    f"select {lit(SIM_NAME)}, 'visits', 'IntakeQueue_SIMULATED_Test_Data.xlsx', 'SIMULATED TEST DATA - NOT REAL PATIENTS', {len(data)}\n"
    f"where not exists {ds};\n",
    f"insert into public.simulation_parameters (dataset_id, parameter, value, basis)\nselect {ds}, v.* from (values\n{values(params)}\n) v(p, v, b)\non conflict do nothing;\n",
    f"insert into public.simulated_visits (dataset_id, {', '.join(heads)})\nselect {ds}, "
    + ", ".join(f"v.{h}::{types[h]}" if h in types else f"v.{h}" for h in heads)
    + f"\nfrom (values\n{values(data)}\n) v({', '.join(heads)})\non conflict do nothing;\n",
]
save("4_simulated_visits.sql", "SIMULATED TEST DATA - NOT REAL PATIENTS.", parts)
