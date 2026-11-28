# Report 2

Frozen as submitted on 2026-11-24 (commit effdfe7; the compiled text matches the submitted
PDF). `data/` holds copies of every CSV the report and its figures read, taken from
`dbt/analysis_outputs/` at that commit, with the same subfolders, and `figures/` the
submitted images. Rerunning dbt does not change this report.

`berdo_completeness.csv`, `office_mixed_use.csv`, `office_ghg_intensity.csv`, and the
`breakeven_cohort` column of `berdo_figure_counts.csv` were exported later from the
submission's DuckDB, when that SQL moved from the figure script into dbt. Redrawing the
figures from `data/` reproduces the submitted ones up to anti-aliasing noise.

- `report 2.typ` reads `data/` and `figures/`.
- `make_berdo_figures.py` redraws the figures from `data/` only. The queries behind that data
  are dbt analysis models (`analysis_berdo_completeness`, `analysis_office_mixed_use`,
  `analysis_office_ghg_intensity`, `analysis_breakeven_acp`, `analysis_berdo_figure_counts`,
  and the rest under `dbt/models/analysis/`), which write the live versions to
  `dbt/analysis_outputs/`.

From the repo root:

```sh
typst compile "report/2/report 2.typ"
uv run python report/2/make_berdo_figures.py   # optional: redraw figures/
```
