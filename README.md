# Startup Exit Prediction: Acquired vs. Shut Down

End-to-end project (MySQL, Python, Power BI) that predicts whether a
venture-funded startup was acquired or shut down, using Crunchbase data.

## Problem
Corporate-development teams and lenders want to prioritize which startups
to look at. Given a company's funding profile, sector and country, can we
rank "likely acquired" above "likely closed"? The model is a prioritization
tool, not a final decision tool.

## Data
- Kaggle "StartUp Investments (Crunchbase)": 54,294 rows x 39 columns.
- Removed 4,856 empty rows and 2 duplicate permalinks, leaving 49,436 companies.
- Modeling subset: companies with a known outcome (acquired or closed),
  **6,295 rows, 58.6% acquired**. Operating companies were excluded
  because their outcome is unknown.
- Cleaning fixes: `funding_total_usd` cast to float, implausible dates
  nulled (3 first/last funding dates before 1980, 87 impossible `founded_at`).

## Approach
1. **SQL (MySQL):** window functions (ROW_NUMBER/RANK/LAG), CTEs and
   cohort analysis. Found survivorship bias in early cohorts and exit
   censoring in late ones (97% acquired in 2000, 92% in 2014), so I used
   no raw calendar-year features.
2. **Features (leakage-aware):** log funding, number of rounds, days from
   founding to first funding, sector, country. Excluded status, identifiers,
   raw years, last-funding date and funding span. All fitted preprocessing
   (imputing, scaling, one-hot with min_frequency=30) runs inside a
   scikit-learn Pipeline, so it is fitted on training data only.
3. **Models:** Dummy, Logistic Regression, Random Forest, XGBoost, compared
   with 5-fold stratified CV on an 80/20 split (5,036 train / 1,259 test).
4. **Explainability:** coefficients, permutation importance, SHAP (XGBoost),
   group-rate tables and a confounding check.
5. **Dashboard (Power BI):** 3 pages (Overview, Drivers, Model results),
   star schema, DAX measures, and a threshold slider that rebuilds the
   confusion matrix.

## Results
| Model | CV ROC-AUC |
|---|---|
| Dummy | 0.500 |
| Logistic Regression (balanced) | 0.770 +/- 0.014 |
| Random Forest (leaf=20) | 0.772 |
| XGBoost | 0.777 |

- All three real models land at about 0.77, so the ceiling is set by the
  features, not the algorithm. I chose **Logistic Regression** for
  interpretability.
- **Test ROC-AUC 0.803 (95% CI 0.778-0.827).** This split was probably
  slightly favorable, so I expect about 0.77-0.80 on new data.
- At threshold 0.50 (test): precision 78.7%, recall 74.3% (acquired);
  recall 71.6% (closed).
- At threshold 0.65 (test): precision 85.7%, recall 50.5%. Each false alarm
  avoided costs about two missed acquisitions.

**Findings (associations, not causes)**
1. **Funding level:** 21% of companies under $0.5M raised were acquired,
   vs. 81% above $20M. Funding is cumulative, so part of this is survival.
2. **Rounds:** 1 round gives 48.6% and 3+ rounds about 80%. Rounds add
   almost nothing once funding is known (permutation importance 0.004).
3. **Geography:** US 65.6%, India 34.0%. Companies with no country listed
   were lowest (about 36% in the train split), probably a data-quality marker.
4. **Sector:** Enterprise Software 80.3% and Analytics 77.5% lead; Clean
   Technology is lowest at 39.9%, and stays low at similar funding levels
   (hypothesis: high capital burn, not tested).

## Dashboard
The confusion matrix on the dashboard matches the Python output exactly (`TP 548`, `FP 148`, `FN 190`, `TN 373`).

### 1. Overview
![Overview](Overview.jpg)

### 2. Drivers
![Drivers](Drivers.jpg)

### 3. Model Results
![Model Results](Model_results.jpg)

## Limitations
- No acquisition date in the data, so there is no true time-to-exit.
- Exit censoring: operating companies were dropped, so late cohorts look
  more "acquired" than they are.
- Some rows are old incumbents or subsidiaries, not startups
  (founding-to-funding gap over 10 years: 82% acquired).
- Cumulative features such as total funding are only partly leak-free,
  because they can include money raised close to the exit.
- Sector labels are self-assigned and noisy. Small categories are unreliable.
- Precision only holds at the 59% base rate of resolved companies.
- The test split was probably favorable (0.803 vs. 0.77 CV).
- SHAP explains XGBoost, while the final model is Logistic Regression
  (the two agree on direction).

## Next steps
Use operating companies with time-aware validation, add acquisition dates,
calibrate probabilities, try text features from category lists, and
monitor drift.

## Repo
`Startup Exit Prediction.ipynb` | `sql/` | `data/` (CSV exports) | `startup_exit_dashboard.pbix` | `README.md`
