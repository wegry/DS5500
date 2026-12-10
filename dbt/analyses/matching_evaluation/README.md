# Production matching evaluation

This evaluation explains where the current BERDO–ComStock matching pipeline has larger leave-one-out (LOO) errors. It uses ComStock outcomes and the existing dbt production settings: 20 neighbors, inverse-distance weighting, and district-energy compatibility. The separate [historical fuel compatibility study](../fuel_compatibility_history/LOO_FUEL_COVERAGE.md) contains the coverage, reliance, and penalty experiments.

## Reproduce from upstream data

Use an isolated checkout with Python 3.14 and the locked project environment. From its root run:

```sh
uv run --locked python dbt/analyses/matching_evaluation/rebuild_matching_evaluation.py
```

The launcher builds the upstream dependencies of the six LOO/validation exports and runs the selected tests. The database and dbt build artifacts stay in the isolated checkout's `dbt/` directory, and the six exports go to `dbt/analysis_outputs/matching_evaluation/upstream/`. The checkout needs the tracked BERDO workbook and dbt seeds, network access to OEDI S3 and OpenEI, and DuckDB support for Excel, remote files, and spatial queries. The verified Windows environment used dbt 2.0.8 and DuckDB 2.0.0. To reuse an existing Windows environment, invoke its Python and pass its absolute dbt executable path with `--dbt`.

### Boston GIS access

On the verified Windows run, GDAL could not open the Boston ZIPs using the configured remote URLs or `file://`, even though both downloads succeeded. Download the configured files without unpacking them, record their hashes, and pass their directory to the launcher:

```powershell
$gis = New-Item -ItemType Directory -Force gis-inputs
foreach ($key in 'boston_buildings_url', 'boston_parcels_url') {
  $url = ((Select-String dbt/dbt_project.yml -Pattern "^  ${key}:").Line -split ': ', 2)[1]
  curl.exe --fail --location --retry 2 --output "$($gis.FullName)/$key.zip" $url
  if ($LASTEXITCODE) { throw "GIS download failed for $key" }
}
Get-FileHash "$($gis.FullName)/*.zip"
uv run --locked python dbt/analyses/matching_evaluation/rebuild_matching_evaluation.py --gis-dir $gis.FullName
```

The launcher serves only those two ZIPs over `127.0.0.1` with HTTP byte-range support. It overrides only the two input URLs and the export directory, and stops the server when dbt exits. The accepted SHA-256 values were `CD2C784D7D8E760F5F21EA5F6132D3DDBEB5FCDF2F1361B49F5EAD0419E62FD0` for roof outlines and `84741D8D75C22B42ADD4EEC1416F5E262E8DB79B58BE9614AC39CB7DD7D9` for parcels.

## Preview and verify

From the isolated checkout root:

```sh
cd dbt
uv run --locked dbt show --profiles-dir . --target-path target/matching_eval --select matching_eval_buildings --limit 10
uv run --locked dbt show --profiles-dir . --target-path target/matching_eval --select matching_eval_groups --limit -1
uv run --locked dbt show --profiles-dir . --target-path target/matching_eval --select matching_eval_berdo_audit --limit -1
uv run --locked dbt compile --profiles-dir . --target-path target/matching_eval --select 'matching_eval_*'
cd ..
uv run --locked python dbt/analyses/matching_evaluation/evaluate_matching.py --compare-archives
```

All three selected-node previews work with dbt 2.0.8. If a dbt installation cannot preview analyses, compile them and use the Python entry point, which executes the same SQL on a read-only DuckDB connection. The separate target path preserves the build's test results. Summaries go to `dbt/analysis_outputs/matching_evaluation/summary/`. Add `--details` for case-level tables or `--figure` for the distribution figure. Archive comparison is optional and happens after the build. No archive, historical script, or historical output is a computational input.

## Verified findings

| Check | Reproduced result |
|---|---|
| Baseline build | 62 selected tests passed. Five comparisons with existing validation CSVs were byte-identical. The 618 offices have all 23 configured upgrades and 14,214 unique predictions per configuration. |
| Production k=20 MAE | 6.650200 pp. Uniform weights with the district rule gave 6.726665 pp, and inverse distance without it gave 6.680486 pp. |
| Building error distribution | Median 4.79 pp, sample SD 5.32 pp, 90th percentile 14.00 pp, and 95th percentile 17.03 pp. The worst 5%, 10%, and 20% of buildings account for 16.7%, 28.5%, and 46.6% of absolute error. |
| Size, fuel, and vintage | Small, medium, and large offices averaged 9.61, 7.30, and 3.58 pp. Floor area was negatively associated with MAE within every heating-fuel class, strongest for fuel oil (Spearman −0.70, 110 buildings) and gas (−0.60, 287). Construction year had little association (−0.04). Oil-heated offices had higher pooled MAE than gas-heated offices within each office type, but electrically heated small offices had the highest applicable heat-pump MAE among small-office fuel groups. |
| District energy | District users averaged 2.32 pp (73 buildings), compared with 7.23 pp (545). District users were larger and had fewer applicable heat-pump outcomes. Within large offices, applicable heat pumps still averaged 5.21 pp for district users (49 buildings) and 7.51 pp for others (181). The groups differ in fuel and retrofit mix. |
| Heat pumps | Applicable outcomes averaged 12.12 pp MAE and −6.36 pp signed error, versus 7.71 and +7.48 pp for non-applicable outcomes. For upgrades 1–3, applicable donors carried 34.7% of weight for applicable targets and 14.1% for non-applicable targets. Applicable cases tended to underpredict savings, especially gas and oil/propane reductions. Non-applicable cases transferred donor savings where simulated emissions were unchanged. |
| Distance and fuel coverage | Mean donor distance correlated negatively with MAE overall (Spearman −0.35), but positively within SmallOffice (+0.32). Weighted fuel coverage had a modest negative correlation overall (−0.17), stronger in SmallOffice (−0.38) than LargeOffice (−0.03). Coverage is donor fuel presence weighted by the held-out fuel mix. It does not encode equipment equivalence or fuel response. |
| New fuel use | All 618 offices consumed baseline electricity. Only upgrade 2 introduced a previously unused fuel: natural gas in 43 applicable predictions. The model omitted 3.16 pp of baseline emissions on average for those cases, with a 10.11 pp maximum. The affected predictions account for 0.80% of observed absolute error, and only one belongs to a top-20 building. |
| Missing stories | After verifying row-level baseline parity, zeroing the stories gap increased MAE from 6.650200 to 6.916247 pp. Large, medium, and small offices changed by +0.605, +0.073, and +0.057 pp. Heat-pump MAE decreased 0.173 pp and other-upgrade MAE increased 0.837 pp. All donor sets changed, the median retained 10 of 20 donors, and 364 buildings worsened while 254 improved. |
| BERDO parcel and story audit | Of 297 matched offices, all have parcel IDs. Thirty IDs had no linked footprint and one linked footprint did not yield a story estimate. Those 31 missing-story cases are input-quality diagnostics. |

All group comparisons are descriptive. Flag cells with fewer than 10 buildings and interpret small fuel groups cautiously. The ComStock heating label is a simulated system classification, while fuel shares are derived from whole-building fuel use. Detailed baseline HVAC labels are absent from the rebuilt database. ComStock tract identifiers are simulation assignments that can overlap across models. BERDO parcel IDs and addresses can support future linkage work, but neighborhoods are not staged and observed BERDO retrofit outcomes are unavailable. The missing-story experiment withholds exact simulated stories and cannot estimate actual BERDO prediction errors.
