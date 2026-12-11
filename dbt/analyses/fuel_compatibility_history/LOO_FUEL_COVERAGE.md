# Historical fuel compatibility investigation

This completed exploratory study contains the fuel coverage, reliance, and incompatibility-penalty experiments. The independent [matching evaluation](../matching_evaluation/README.md) evaluates the production configuration from the current dbt pipeline.

## Reproduction

Use Python 3.14 and the locked project environment (`uv sync --locked` from the repository root). These scripts import DuckDB, NumPy, Matplotlib, Jinja2, and PyYAML. The existing Windows virtual environment also works by replacing `uv run --locked python` below with `./.venv/Scripts/python.exe`.

Use a populated, checkpointed DuckDB snapshot with no accompanying `.wal` file. It must resolve `int_comstock_models` (baseline match features, fuel kWh, applicability, and all 23 upgrade simulations for every eligible office), `int_berdo_match_buildings` (BERDO cohort and fuel emissions factors), `berdo_comstock_type_crosswalk` (eligible ComStock types), and `berdo_decision_options` (local option scope). Include all dependencies of these relations if they are views. To reproduce the published results, use the supplied 618-office snapshot or rebuild its inputs and verify the cohort, scope and archive comparisons. The snapshot is a local input outside Git. The repository README describes the upstream dbt build and data requirements. If rebuilding, use a separate checkout or build directory because dbt writes its own database and analysis exports.

Build the upstream LOO relations using the [isolated rebuild instructions](../matching_evaluation/README.md), including the Boston GIS workaround if needed. Supply the directory with the regenerated `loo_by_upgrade.csv` and `loo_k_summary.csv` as `--reference-dir`. These are historical benchmark checks. The reconstruction uses the explicit 23-ID scope below and fuel use from the supplied database. The default reference directory is `dbt/analysis_outputs/matching_evaluation/upstream`.

For the exact archived benchmarks, extract the reference directory from commit `4215c9d` into a scratch directory. Run this from the repository root after creating `scratch`.

```sh
git archive --format=tar --output=scratch/fuel-refs.tar 4215c9d dbt/analyses/loo_fuel_reference
tar -xf scratch/fuel-refs.tar -C scratch
```

Use `scratch/dbt/analyses/loo_fuel_reference` as the reference directory in that case. The fresh upstream build reproduces the 23-upgrade evaluation. Reproducing the original 13-option local-scope comparison and the original database SHA-256 requires the original snapshot. With either database, run coverage and penalty against the same checkpointed file, keeping its basename `ds5500.duckdb` for stored view resolution.

Run in order from the repository root, substituting the database and reference-directory paths.

```sh
uv run --locked python dbt/analyses/fuel_compatibility_history/loo_fuel_coverage.py --database DB_PATH --reference-dir REF_DIR
uv run --locked python dbt/analyses/fuel_compatibility_history/loo_fuel_reliance.py
uv run --locked python dbt/analyses/fuel_compatibility_history/loo_fuel_penalty.py --database DB_PATH --reference-dir REF_DIR
```

Set `LOO_FUEL_OUTPUT_DIR` to use a separate output directory. Use the same setting for all three commands.

Coverage and penalty open the snapshot read-only and use connection-local relations. Coverage renders the dbt neighbor model and shared matching macros with Jinja. All three runs write to `dbt/analysis_outputs/loo_fuel_coverage/` or its follow-up subdirectories. Run coverage to completion before either follow-up, including when regenerating the two ignored detail CSVs. Coverage records SHA-256 digests of the snapshot and the six baseline exports consumed by the follow-ups. Reliance verifies its two CSVs against that record. Penalty verifies all six CSVs, requires a byte-identical snapshot, and checks row-level agreement at lambda zero.

## Pinned baseline

- Use 20 neighbors, inverse-distance weighting with 0.000001 added to distance, binary district compatibility, and unit coefficients for size, EUI, fuel, and stories. The held-out `comstock_id` is excluded before ranking.
- The archived validation scope is **1, 2, 3, 4, 6, 7, 12, 15, 19, 20, 21, 29, 43, 46, 48, 49, 52, 54, 55, 56, 57, 58, 65**. The supplied snapshot's `berdo_decision_options` contains 13 of these. The ten absent IDs are **1, 2, 3, 4, 6, 7, 15, 19, 20, 21**. Their simulations are present and all three investigations use them. The 13-option subset has MAE of 6.58 pp versus 6.65 pp for the archived scope under the same matching settings. These two values summarize different mixes of outcomes.
- Heat pump classes follow the upgrade names and `dbt/seeds/comstock_package_components.csv`. Standalone IDs are **1, 2, 4, 12, 15, 29**. Heat pump options with an added ventilation or envelope measure are **3, 6, 7**. The numbered heat pump packages are **55–58**. All three classes count toward the binary heat pump split.
- Emissions use the archived LOO's 2025 convention. For each fuel, take the median of BERDO reported kgCO₂e/kWh among matched-building cohort records with positive use, using electricity divided by four when district cooling has no factor. `fuel_factors.csv` records the actual coefficients. The same factors apply to baseline, prediction, and simulated outcome. The 2030 electricity index from the Monte Carlo residual export is outside this analysis.

## Measures and outputs

LOO and live BERDO matching share the distance and weighting formulas. LOO draws donors across the eligible ComStock office types and uses exact simulated stories. Live matching applies the property-type crosswalk to each BERDO building and uses estimated stories where available, with a zero stories gap otherwise. Live predictions also use each building's reported per-fuel emissions factors.

| Output | Contents |
|---|---|
| `selected_neighbors.csv` | One row per held-out building and ranked neighbor. Raw inverse-distance weight and matching distance. |
| `fuel_coverage.csv`, `building_coverage.csv` | Weighted and equal-weight fuel presence, the raw weighted denominator and normalized weighted mean kWh, zero support, and baseline emissions shares. Building coverage averages the fuel coverage values using baseline emissions shares. Effective neighbor count is `sum(w)^2 / sum(w^2)`. Mean match distance is the arithmetic mean across the 20 neighbors. Zero-baseline fuels are retained in the detailed table and have zero weight in the building metric. |
| `fuel_errors.csv`, `building_errors.csv` | Actual and predicted retrofit kWh by fuel, total emissions and savings, per-fuel kgCO₂e and percentage-point residuals, and applicability. All percentage-point residuals use **total held-out baseline emissions** as the denominator. Positive signed error means predicted savings exceed simulated savings. |
| `coverage_groups.csv`, `spearman.csv` | Building and baseline-fuel results by upgrade, heat pump class, and held-out applicability. Coverage groups are exactly 0, (0, 25), [25, 50), [50, 75), and [75, 100] percent. Each building-upgrade outcome contributes one observation at building grain or one per consumed fuel at fuel grain. Spearman uses average ranks for ties and is blank for constant variables or fewer than three observations. Coverage is rounded to 12 fractional decimals for ties and binning only. |
| `structural_cases.csv`, `structural_summary.csv` | New fuel consumption from zero held-out baseline, and positive held-out baseline fuels with a pooled denominator below 1% of total pooled baseline energy or a transfer ratio of at least 10. The denominator criterion excludes zero support, tracked separately in the summary. The cutoff is a diagnostic and does not change predictions. |
| `baseline_summary.csv`, `archive_comparison.csv`, `upgrade_list_comparison.csv`, `upgrade_scope.csv`, `verification.json` | Archived baseline parity, the local option subset, analysis settings, and integrity checks. |
| `coverage_groups.svg`, `heat_pump_fuel_errors.svg` | Group MAE with building-clustered intervals where estimable, and applicable heat pump per-fuel error by building. |

The predictor pools weighted retrofit and baseline kWh by fuel and uses their ratio, with a ratio of 1 if the pooled baseline denominator is zero. It applies that ratio to the held-out baseline. Applicability is recorded on held-out and neighboring models. Non-applicable neighbors stay in the pool, consistent with production. The analysis checks that the baseline-coverage and upgrade prediction joins preserve neighbor counts, total weights, and the weighted baseline denominators.

Group MAE intervals and pooled building-grain heat pump versus non-heat-pump Spearman intervals use 2,000 percentile bootstrap draws over held-out building IDs (seed 5500). Each sampled building carries its observed upgrades for that slice, and estimates weight observations equally. Intervals are omitted below 10 building clusters. Upgrade- and fuel-specific correlations are descriptive. Resampling held-out buildings addresses repeated upgrades, but cannot fully account for shared neighbors or common simulation prototypes.

## Interpretation

The reconstructed baseline agrees with the archive at reported precision across 618 buildings and 14,214 outcomes. For heat pumps, the weighted building-level Spearman correlation moves from −0.173 across all outcomes to −0.097 among applicable outcomes. Among applicable cases, the package and add-on estimates are −0.199 and +0.305, respectively. These comparisons are descriptive and have no formal between-slice contrast. Building-level weighted coverage is at least 50% in this cohort, so the lower groups have no building observations. Individual fuel coverage has a wider range. The total-emissions normalization of per-fuel residuals means that a fuel contributing little to baseline emissions can have a small residual in percentage points even when its own fuel-use error is large.

Coverage, fuel mix, HVAC applicability, and upgrade severity can all vary together. The matching configuration was selected using related LOO results, electricity coverage is constant, and multiple exploratory summaries use the same simulated buildings. The results describe associations for these ComStock offices and do not establish a causal effect or real-world BERDO accuracy.

## Fuel reliance follow-up

The reliance script reads the verified `fuel_errors.csv` and `building_errors.csv` from the coverage run and writes to `fuel_reliance/`. It verifies the source join and residual identities before evaluating applicable heat pump outcomes.

For each fuel, the original absolute error is 100 times the absolute fuel emissions residual divided by **total building baseline emissions**. The follow-up divides by **the held-out fuel's own baseline emissions**. For positive fuel baselines, the original error equals the fuel-normalized error multiplied by the fuel's baseline emissions share. Zero fuel baselines are excluded from both outcomes in paired comparisons. Those observations and their distinct buildings are counted in `coverage_and_reliance.csv`. The original structural diagnostics retain new fuel use.

- **Denominator sensitivity.** Compare all positive denominators, at least 100 kgCO₂e, the primary floor of 100 kgCO₂e and 1% of building emissions, and a stricter floor of 1,000 kgCO₂e and 5%. These are exploratory thresholds. `normalization_sensitivity.csv` compares both normalizations on identical samples and records exclusions. Coverage versus reliance is evaluated once per building per fuel in `coverage_and_reliance.csv`.
- **Within-reliance analysis.** `within_reliance.csv` reports both Spearman correlations and both sample counts within the primary sample at baseline shares below 5%, 5–<15%, 15–<30%, 30–<60%, and 60–100%. Correlations are suppressed for fewer than 20 buildings or a constant variable. Outcomes are weighted equally within each slice.
- **Regressions.** `fuel_regression.csv` estimates changes in absolute error in percentage points per 10 percentage points of higher weighted coverage. It compares unadjusted, fuel-share-only, upgrade/office/distance, and fully adjusted specifications. The latter includes continuous baseline fuel share, upgrade and office-type fixed effects, and mean neighbor distance. Primary and stricter floors are both reported for natural gas and oil/propane. `building_family_regression.csv` uses total building absolute error and overall coverage. Its reliance terms are the four nonelectric baseline emissions shares, with electricity implicit because shares sum to one. Intervals are approximate 95% Wald intervals with CR1 standard errors clustered by held-out building. The same building can contribute several upgrade outcomes. Models with fewer than 20 buildings, constant exposure, or rank deficiency are flagged.
- **Figures.** `coverage_and_reliance.svg` plots one observation per building and fuel. `coverage_regression.svg` shows unadjusted and fully adjusted slopes for both normalizations.

In the primary natural-gas sample, the building-normalized slope shifted from +1.38 pp unadjusted to −0.16 pp fully adjusted per 10 pp higher coverage (95% interval [−0.64, +0.33]). The fully adjusted fuel-normalized gas slope was −0.17 pp [−1.81, +1.47]. For oil/propane, the corresponding fuel-normalized slope was −2.85 pp [−4.85, −0.85]. These estimates show sensitivity to the outcome denominator and adjustment, with different patterns by fuel.

The adjustment models are linear and descriptive. Fuel shares are part of the construction of aggregate coverage and are mathematically linked to building-normalized fuel error. Shared neighbors and simulation prototypes can still induce dependence across clusters. The intervals are pointwise across the exploratory specifications and subgroups. Treat subgroup differences as exploratory, especially where coverage or reliance ranges are narrow.

## Experimental fuel incompatibility penalty

The penalty script uses the same snapshot as coverage, compares lambda zero with the verified coverage exports, and writes to `fuel_penalty/`.

Within the existing district-compatible candidate pool, the penalty for a target and candidate is the sum of the target's baseline emissions shares for fuels with zero candidate baseline kWh. Shares use the same five fuels and 2025 factors as the original LOO. The adjusted distance is the original distance plus lambda times this penalty. For lambda in **0, 0.25, 0.5, 1, 2**, rank on adjusted distance and ComStock ID, keep 20, and use the adjusted distance in the existing inverse-distance weight formula. The held-out building is excluded before either ranking. Penalty calculation uses baseline information only. The study calls the same pooled-ratio prediction SQL as the original analysis.

| Output | Contents |
|---|---|
| `prediction_accuracy.csv` | Building emissions errors in percentage points for the full cohort, heat pump and non-heat-pump outcomes, families, and individual upgrades. Heat pump, family, and upgrade results include applicable-only slices. Reports MAE, median, and 90th-percentile absolute error and paired differences from lambda zero. |
| `normalized_fuel_error.csv` | Applicable heat-pump absolute errors normalized by the target fuel's baseline emissions. Reports natural gas and oil/propane under the same four denominator floors used in the reliance follow-up. |
| `coverage.csv` | Mean weighted coverage across buildings, for the emissions-weighted aggregate and each fuel among baseline users. Overall zero support counts unsupported building-by-fuel pairs. |
| `matching.csv` | Mean original and adjusted distances of the selected neighbors, effective neighbor count, original neighbor overlap, and average incompatibility penalty. Distances are averaged across neighbors then across held-out buildings. |
| `verification.json` | Row-level comparison with the frozen lambda-zero exports and integrity checks for each strength. |
| `paired_accuracy.svg`, `fuel_coverage.svg` | Paired MAE differences with intervals and mean coverage across strengths. |

Every comparison uses identical held-out building and upgrade observations. The 95% percentile intervals use 2,000 paired bootstrap draws over building IDs (seed 5500), carrying each sampled building's outcomes together. MAE, coverage, and match diagnostic differences have intervals where estimable. The overall median and 90th-percentile difference intervals recompute both quantiles in each draw. The intervals are pointwise and do not adjust for searching across strengths or outcomes. Shared neighbors and simulation-prototype dependence remain outside the bootstrap.

Applicable heat-pump MAE was 12.12 pp at lambda zero. All four nonzero strengths increased the observed MAE by 0.02–0.28 pp, so the study did not select a strength for nested validation. At lambda 2, mean emissions-weighted coverage rose from 92.11% to 98.70%, while applicable heat-pump MAE increased by 0.28 pp (pointwise 95% interval [+0.02, +0.57]). The observed pooled and non-heat-pump MAE decreases were small, and all pooled intervals spanned zero. A future selection exercise would need separate tuning and evaluation building groups, with evaluation buildings excluded from tuning donor pools. The experiment changes ranking and weighting together. Fuel presence is a binary proxy for compatibility and does not encode HVAC system equivalence.
