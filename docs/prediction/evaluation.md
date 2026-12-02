# Test of the possible-trends forecast

**Simulated data · possible trend for staff review · not a diagnosis**

Made by `dart run tool/evaluate_forecast.dart`. Do not edit by hand.

- Data: `supabase/datasets/5_simulated_weekly_counts.sql`, 152 weeks, 138 barangay series.
- Trained on all weeks but the last 12, then tested on those in 3 rounds of 4-week forecasts.
- Error: mean absolute error (MAE) in cases a week. Lower is better; the moving average wins ties.
- These numbers show how the method does on simulated data. They say nothing about real cases.

## All barangays together

| Category | MAE, moving average | MAE, linear regression | Used |
|---|---|---|---|
| Acute Bloody Diarrhea | 2.29 | 1.84 | Linear regression |
| Acute Respiratory Infection (>5 years old) | 12.71 | 11.41 | Linear regression |
| Acute Watery Diarrhea | 3.25 | 3.50 | Moving average |
| Hypertension | 10.33 | 7.78 | Linear regression |
| Influenza-Like Illness | 4.58 | 3.77 | Linear regression |
| Typhoid and Paratyphoid Fever | 1.42 | 1.30 | Linear regression |

## Each barangay on its own

| Category | Regression closer in | Mean MAE, moving average | Mean MAE, linear regression |
|---|---|---|---|
| Acute Bloody Diarrhea | 9 of 23 | 0.25 | 0.24 |
| Acute Respiratory Infection (>5 years old) | 18 of 23 | 1.33 | 1.23 |
| Acute Watery Diarrhea | 16 of 23 | 0.41 | 0.41 |
| Hypertension | 17 of 23 | 1.06 | 0.99 |
| Influenza-Like Illness | 17 of 23 | 0.68 | 0.62 |
| Typhoid and Paratyphoid Fever | 13 of 23 | 0.22 | 0.22 |

## Weights learned (all barangays together, trained on all weeks)

Change in weekly cases when the input is one standard deviation above its average.

| Category | Training weeks | Average | Cases 1 week before | Cases 2 weeks before | Average of the 4 weeks before | Time of year (sine) | Time of year (cosine) |
|---|---|---|---|---|---|---|---|
| Acute Bloody Diarrhea | 148 | 3.86 | -0.18 | -0.31 | 0.46 | -0.05 | -0.30 |
| Acute Respiratory Infection (>5 years old) | 148 | 42.49 | 5.84 | 0.18 | 2.35 | -4.39 | 0.94 |
| Acute Watery Diarrhea | 148 | 10.55 | 0.75 | 0.02 | 0.31 | 0.45 | -1.02 |
| Hypertension | 148 | 30.43 | 2.75 | 1.35 | 1.86 | -0.34 | -1.33 |
| Influenza-Like Illness | 148 | 15.14 | 1.28 | 1.41 | -1.13 | -3.19 | -0.77 |
| Typhoid and Paratyphoid Fever | 148 | 3.72 | -0.42 | -0.37 | 0.74 | -0.14 | -0.73 |
