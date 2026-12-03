# Test of the possible-trends forecast

**Simulated data · possible trend for staff review · not a diagnosis**

Made by `dart run tool/evaluate_forecast.dart`. Do not edit by hand.

- Data: `supabase/datasets/weekly_counts_2020_2026.txt`, 361 weeks, 454 barangay series.
- Trained on all weeks but the last 52, then tested on those in 13 rounds of 4-week forecasts.
- Error: mean absolute error (MAE) in cases a week. Lower is better; the moving average wins ties.
- These numbers show how the method does on simulated data. They say nothing about real cases.

## All barangays together

| Category | MAE, moving average | MAE, linear regression | Used |
|---|---|---|---|
| Acute Bloody Diarrhea | 0.95 | 0.87 | Linear regression |
| Acute Hemorrhagic Fever | 1.33 | 1.20 | Linear regression |
| Acute Respiratory Infection (<5 years old) | 3.30 | 3.17 | Linear regression |
| Acute Respiratory Infection (>5 years old) | 7.72 | 6.85 | Linear regression |
| Acute Watery Diarrhea | 2.21 | 2.32 | Moving average |
| Animal Bites | 3.29 | 2.97 | Linear regression |
| Bronchitis | 1.80 | 1.46 | Linear regression |
| Chronic Obstructive Pulmonary Disease | 1.19 | 1.04 | Linear regression |
| Diseases of the Heart | 1.59 | 1.40 | Linear regression |
| Fever of Unknown Origin | 1.11 | 1.14 | Moving average |
| Hypertension | 8.16 | 6.94 | Linear regression |
| Influenza-Like Illness | 3.34 | 2.83 | Linear regression |
| Leptospirosis | 0.66 | 0.61 | Linear regression |
| Pneumonia | 1.59 | 1.44 | Linear regression |
| Skin Diseases | 3.17 | 3.06 | Linear regression |
| Tuberculosis (all forms) | 3.12 | 2.87 | Linear regression |
| Typhoid and Paratyphoid Fever | 0.98 | 0.88 | Linear regression |
| Urinary Tract Infection | 1.93 | 1.84 | Linear regression |
| Viral hepatitis | 0.56 | 0.47 | Linear regression |

## Each barangay on its own

| Category | Regression closer in | Mean MAE, moving average | Mean MAE, linear regression |
|---|---|---|---|
| Acute Bloody Diarrhea | 9 of 24 | 0.08 | 0.08 |
| Acute Hemorrhagic Fever | 8 of 24 | 0.10 | 0.10 |
| Acute Respiratory Infection (<5 years old) | 19 of 24 | 0.48 | 0.44 |
| Acute Respiratory Infection (>5 years old) | 18 of 24 | 0.78 | 0.71 |
| Acute Watery Diarrhea | 9 of 24 | 0.30 | 0.30 |
| Animal Bites | 18 of 24 | 0.45 | 0.41 |
| Bronchitis | 15 of 24 | 0.17 | 0.15 |
| Chronic Obstructive Pulmonary Disease | 14 of 24 | 0.10 | 0.10 |
| Diseases of the Heart | 17 of 24 | 0.16 | 0.15 |
| Fever of Unknown Origin | 13 of 24 | 0.12 | 0.12 |
| Hypertension | 17 of 24 | 0.92 | 0.87 |
| Influenza-Like Illness | 19 of 24 | 0.36 | 0.32 |
| Leptospirosis | 12 of 24 | 0.05 | 0.05 |
| Pneumonia | 13 of 24 | 0.19 | 0.18 |
| Skin Diseases | 10 of 24 | 0.38 | 0.39 |
| Tuberculosis (all forms) | 19 of 24 | 0.42 | 0.38 |
| Typhoid and Paratyphoid Fever | 10 of 24 | 0.08 | 0.08 |
| Urinary Tract Infection | 10 of 24 | 0.27 | 0.27 |
| Viral hepatitis | 9 of 22 | 0.03 | 0.03 |

## The "possible increase" mark, over the test rounds

How often the cases really rose above the 4 weeks before, after a round was marked. The rule in use needs a rise above the
usual error of the chosen method; marking any rise at all is shown to compare. The usual error and the chosen method come from the
same test weeks, so real results would be a little lower.

| Series | Any rise: marked | really rose | Above the usual error (used): marked | really rose | All rounds | really rose |
|---|---|---|---|---|---|---|
| All barangays together | 92 | 60 (65%) | 14 | 12 (86%) | 247 | 110 (45%) |
| Each barangay | 1931 | 734 (38%) | 240 | 159 (66%) | 5902 | 1311 (22%) |

## Weights learned (all barangays together, trained on all weeks)

Change in weekly cases when the input is one standard deviation above its average.

| Category | Training weeks | Average | Cases 1 week before | Cases 2 weeks before | Average of the 4 weeks before | Time of year (sine) | Time of year (cosine) |
|---|---|---|---|---|---|---|---|
| Acute Bloody Diarrhea | 357 | 1.13 | 0.04 | -0.03 | 0.21 | -0.05 | -0.09 |
| Acute Hemorrhagic Fever | 357 | 1.46 | -0.11 | 0.04 | 0.46 | -0.37 | -0.22 |
| Acute Respiratory Infection (<5 years old) | 357 | 8.79 | 0.21 | 0.85 | 1.41 | -0.90 | -0.30 |
| Acute Respiratory Infection (>5 years old) | 357 | 14.96 | 1.89 | 0.68 | 2.33 | -1.44 | -0.67 |
| Acute Watery Diarrhea | 357 | 5.81 | 0.48 | 0.25 | 0.54 | -0.06 | -0.47 |
| Animal Bites | 357 | 7.54 | 0.53 | 0.48 | -0.12 | -0.10 | -0.22 |
| Bronchitis | 357 | 1.90 | 0.14 | 0.09 | 0.23 | -0.38 | -0.04 |
| Chronic Obstructive Pulmonary Disease | 357 | 1.09 | 0.19 | 0.10 | 0.10 | -0.02 | 0.04 |
| Diseases of the Heart | 357 | 1.97 | 0.13 | -0.00 | 0.12 | 0.12 | -0.07 |
| Fever of Unknown Origin | 357 | 1.75 | 0.11 | -0.03 | 0.43 | -0.45 | -0.30 |
| Hypertension | 357 | 27.17 | 3.00 | 0.00 | 1.32 | 0.48 | -0.64 |
| Influenza-Like Illness | 357 | 5.41 | 0.55 | 0.32 | 0.65 | -0.70 | -0.22 |
| Leptospirosis | 357 | 0.64 | -0.01 | -0.11 | 0.27 | -0.23 | -0.04 |
| Pneumonia | 357 | 2.60 | 0.18 | -0.14 | 0.67 | -0.35 | 0.05 |
| Skin Diseases | 357 | 7.57 | 0.29 | 0.04 | 0.79 | -0.33 | -0.03 |
| Tuberculosis (all forms) | 357 | 6.98 | 0.16 | -0.03 | 0.99 | -0.29 | -0.01 |
| Typhoid and Paratyphoid Fever | 357 | 1.09 | 0.04 | -0.01 | 0.17 | -0.10 | -0.10 |
| Urinary Tract Infection | 357 | 4.83 | -0.19 | -0.07 | 0.89 | -0.13 | 0.12 |
| Viral hepatitis | 357 | 0.29 | -0.05 | -0.04 | 0.08 | -0.02 | 0.02 |
