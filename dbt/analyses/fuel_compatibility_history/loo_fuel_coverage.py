"""Reconstruct LOO on a read-only DuckDB snapshot and export fuel-coverage diagnostics."""

import argparse
import csv
from collections import defaultdict
from hashlib import file_digest
import json
import os
from pathlib import Path

import duckdb
from jinja2 import Environment, StrictUndefined
import matplotlib
import numpy as np
import yaml

matplotlib.use("Agg")
matplotlib.rcParams.update({"svg.hashsalt": "loo-fuel-coverage", "svg.fonttype": "none"})
import matplotlib.pyplot as plt

DBT = Path(__file__).resolve().parents[2]
OUT = Path(os.environ.get("LOO_FUEL_OUTPUT_DIR", DBT / "analysis_outputs" / "loo_fuel_coverage"))
REFERENCE = DBT / "analysis_outputs" / "matching_evaluation" / "upstream"
DEFAULT_DATABASE = DBT / "ds5500.duckdb"
ERROR_EXPORTS = ("building_errors", "fuel_errors")
PARITY_EXPORTS = ("selected_neighbors", *ERROR_EXPORTS, "fuel_coverage",
                  "building_coverage", "fuel_factors")
FUELS = ("electricity", "natural_gas", "oil_propane", "district_heating", "district_cooling")
UPGRADES = (1, 2, 3, 4, 6, 7, 12, 15, 19, 20, 21, 29, 43, 46, 48, 49, 52, 54, 55, 56, 57, 58, 65)
HEAT_PUMP = {
    "standalone_heat_pump": (1, 2, 4, 12, 15, 29),
    "heat_pump_with_addon": (3, 6, 7),
    "heat_pump_package": (55, 56, 57, 58),
}
SETTINGS = {"match_k": 20, "match_weighting": "inverse_distance", "match_district_rule": True,
            **{f"match_w_{term}": 1 for term in ("size", "eui", "fuel", "stories")}}
BINS = ("0%", ">0–<25%", "25–<50%", "50–<75%", "75–100%")
DRAWS, SEED, MIN_CLUSTERS = 2000, 5500, 10
SMALL_SHARE = 0.01


def read_csv(path):
    with path.open(newline="", encoding="utf-8") as file:
        return list(csv.DictReader(file))


def sha256(path):
    with path.open("rb") as file:
        return file_digest(file, "sha256").hexdigest()


def snapshot_sha256(database):
    if database.with_name(database.name + ".wal").exists():
        raise ValueError("Use a checkpointed DuckDB snapshot without a WAL file")
    return sha256(database)


def verify_coverage_exports(tables):
    try:
        report = json.loads((OUT / "verification.json").read_text(encoding="utf-8"))
        for table in tables:
            name = f"{table}.csv"
            if sha256(OUT / name) != report["export_sha256"][name]:
                raise ValueError(f"{name} differs from the completed coverage run")
        return report["database_sha256"]
    except (FileNotFoundError, KeyError) as exc:
        raise ValueError("Run loo_fuel_coverage.py first to generate the verified coverage exports") from exc


def write_csv(name, rows):
    with (OUT / f"{name}.csv").open("w", newline="", encoding="utf-8") as file:
        writer = csv.DictWriter(file, rows[0].keys(), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def materialize(con, archived):
    project = yaml.safe_load((DBT / "dbt_project.yml").read_text(encoding="utf-8"))["vars"]
    for key, value in SETTINGS.items():
        if project.get(key, 1) != value:
            raise ValueError(f"Production setting {key} differs from archived analysis settings")
    if tuple(sorted({int(row["upgrade_id"]) for row in archived})) != UPGRADES:
        raise ValueError("Archived upgrade IDs differ from the pinned validation list")
    con.execute("""create temp table upgrade_scope (
        upgrade_id integer primary key, upgrade_class varchar, is_heat_pump boolean,
        in_local_decision_options boolean, upgrade_name varchar)""")
    labels = {i: label for label, ids in HEAT_PUMP.items() for i in ids}
    snapshot = {i for (i,) in con.sql("select distinct upgrade_id from berdo_decision_options").fetchall()}
    names = dict(con.sql("select upgrade_id, any_value(upgrade_name) from int_comstock_models group by 1").fetchall())
    con.executemany("insert into upgrade_scope values (?, ?, ?, ?, ?)", [
        (i, labels.get(i, "non_heat_pump"), i in labels, i in snapshot, names[i]) for i in UPGRADES
    ])
    run_prediction(con)
    return sorted(snapshot - {0})


def run_prediction(con, selection=None):
    env = Environment(undefined=StrictUndefined)
    env.globals.update(ref=lambda name: name, var=lambda name, default=None: SETTINGS.get(name, default))
    macros = (DBT / "macros" / "matching.sql").read_text(encoding="utf-8")
    neighbors = (DBT / "models" / "analysis" / "analysis_loo_neighbors.sql").read_text(encoding="utf-8")
    ranked = env.from_string(macros + neighbors).render() if selection is None else None
    sql = Path(__file__).with_suffix(".sql").read_text(encoding="utf-8")
    con.execute(env.from_string(macros + sql).render(loo_neighbors=ranked, fuels=FUELS, selection=selection))


def verify(con):
    k = SETTINGS["match_k"]
    upgrades = len(UPGRADES)
    checks = {
        "self_matches": "select count(*) from selected_neighbors where held_out_id = neighbor_id",
        "duplicate_neighbors": """select count(*) from (select held_out_id, neighbor_id
            from selected_neighbors group by all having count(*) <> 1)""",
        "neighbor_count_or_rank": f"""select count(*) from (select held_out_id from selected_neighbors
            group by 1 having count(*) <> {k} or count(distinct match_rank) <> {k})""",
        "missing_held_out_building": """select count(*) from (
            select distinct held_out_id from ranked_neighbors
            except select held_out_id from building_coverage)""",
        "district_mismatches": """select count(*) from selected_neighbors n
            join office_energy h on h.comstock_id=n.held_out_id and h.upgrade_id=0
            join office_energy b on b.comstock_id=n.neighbor_id and b.upgrade_id=0
            where (h.district_heating_kwh+h.district_cooling_kwh > 0)
                <> (b.district_heating_kwh+b.district_cooling_kwh > 0)""",
        "energy_grid": f"""select count(*) from (select comstock_id from office_energy group by 1
            having count(*) <> {upgrades + 1} or count(distinct upgrade_id) <> {upgrades + 1})""",
        "missing_or_invalid_fuel_data": """select count(*) from office_fuels
            where kwh is null or not isfinite(kwh) or kwh < 0 or applicability is null""",
        "missing_or_invalid_factors": """select count(*) from fuel_factors
            where factor_kgco2e_per_kwh is null or not isfinite(factor_kgco2e_per_kwh)
                or factor_kgco2e_per_kwh <= 0""",
        "energy_on_nonapplicable_rows": """select count(*) from office_fuels u
            join office_fuels b using (comstock_id, fuel) where b.upgrade_id=0
                and u.upgrade_id<>0 and not u.applicability
                and abs(u.kwh-b.kwh) > 1e-7 * greatest(1, b.kwh)""",
        "weight_normalization": """select count(*) from (
            select n.held_out_id from selected_neighbors n join neighbor_summary s using (held_out_id)
            group by n.held_out_id having abs(sum(n.match_weight/s.total_weight)-1) > 1e-10
            or count(*) filter (where not isfinite(n.match_weight) or n.match_weight <= 0) > 0)""",
        "fuel_coverage_ranges": """select count(*) from fuel_coverage
            where weighted_coverage is null or weighted_coverage not between 0 and 1.0000000001
               or unweighted_coverage not between 0 and 1 or zero_support <> (weighted_coverage = 0)""",
        "emissions_shares": """select count(*) from (select held_out_id from fuel_coverage
            group by 1 having abs(sum(baseline_emissions_share)-1) > 1e-10
            or count(baseline_emissions_share) <> 5 or count(*) <> 5)""",
        "prediction_pool_mismatch": """select count(*) from fuel_errors f
            join neighbor_summary n using (held_out_id)
            where f.prediction_neighbor_count <> n.neighbor_count
            or abs(f.prediction_weight_sum/n.total_weight-1) > 1e-10
            or abs(f.prediction_baseline_kwh_sum-f.weighted_baseline_kwh_sum)
                > 1e-10 * greatest(1, f.weighted_baseline_kwh_sum)""",
        "duplicate_or_incomplete_fuel_predictions": """select count(*) from (
            select held_out_id, upgrade_id from fuel_errors group by all
            having count(*) <> 5 or count(distinct fuel) <> 5)""",
        "duplicate_or_incomplete_building_predictions": f"""select count(*) from (
            select c.held_out_id from building_coverage c left join building_errors e using (held_out_id)
            group by 1 having count(e.upgrade_id) <> {upgrades}
                or count(distinct e.upgrade_id) <> {upgrades})""",
        "building_coverage_ranges": f"""select count(*) from building_coverage
            where emissions_weighted_coverage is null
            or emissions_weighted_coverage not between 0 and 1.0000000001
            or emissions_unweighted_coverage not between 0 and 1.0000000001
            or effective_neighbor_count not between 1 and {k} + 1e-10
            or not isfinite(mean_matching_distance) or mean_matching_distance < 0""",
        "residual_units_and_sign": """select count(*) from (
            select b.held_out_id, b.upgrade_id from building_errors b
            join fuel_errors f using (held_out_id, upgrade_id) group by all
            having abs(sum(f.signed_error_pp)-any_value(b.signed_error_pp)) > 1e-8
            or not isfinite(any_value(b.absolute_error_pp))
            or sum(f.baseline_kgco2e) <= 0 or any_value(b.gfa_sqft) <= 0)""",
        "new_fuel_prediction": """select count(*) from fuel_errors
            where new_fuel_use and (predicted_retrofit_kwh <> 0 or signed_error_kgco2e <= 0)""",
    }
    results = {name: con.sql(query).fetchall()[0][0] for name, query in checks.items()}
    if any(results.values()):
        raise ValueError(f"Failed reconstruction checks: { {k: v for k, v in results.items() if v} }")
    return results


def export_query(con, name, query):
    relation = con.sql(query)
    relation.write_csv(str(OUT / f"{name}.csv"))


def ranks(values):
    _, inverse, counts = np.unique(values, return_inverse=True, return_counts=True)
    midranks = np.cumsum(counts) - (counts - 1) / 2
    return midranks[inverse]


def spearman(x, y):
    if len(x) < 3 or np.ptp(x) == 0 or np.ptp(y) == 0:
        return None
    return float(np.corrcoef(ranks(x), ranks(y))[0, 1])


def cluster_mae(ids, errors, rng):
    _, index = np.unique(ids, return_inverse=True)
    counts = np.bincount(index)
    if len(counts) < MIN_CLUSTERS:
        return None, None
    totals = np.bincount(index, weights=errors)
    samples = rng.integers(len(counts), size=(DRAWS, len(counts)))
    means = totals[samples].sum(axis=1) / counts[samples].sum(axis=1)
    return np.quantile(means, [0.025, 0.975])


def cluster_spearman(ids, x, y, rng):
    clusters = [np.flatnonzero(ids == i) for i in np.unique(ids)]
    if len(clusters) < MIN_CLUSTERS or spearman(x, y) is None:
        return None, None
    estimates = []
    for sample in rng.integers(len(clusters), size=(DRAWS, len(clusters))):
        rows = np.concatenate([clusters[i] for i in sample])
        estimate = spearman(x[rows], y[rows])
        if estimate is not None:
            estimates.append(estimate)
    return np.quantile(estimates, [0.025, 0.975]) if estimates else (None, None)


def evaluate(con):
    slices = defaultdict(list)
    for row in con.sql("""
        select 'building' as grain, 'all_fuels' as fuel, held_out_id, upgrade_id, upgrade_class,
               is_heat_pump, held_out_applicable, emissions_weighted_coverage as weighted,
               emissions_unweighted_coverage as unweighted, signed_error_pp, absolute_error_pp
        from building_errors
        union all
        select 'fuel', fuel, held_out_id, upgrade_id, upgrade_class, is_heat_pump,
               held_out_applicable, weighted_coverage, unweighted_coverage,
               signed_error_pp, absolute_error_pp
        from fuel_errors where baseline_kwh > 0
        order by grain, fuel, held_out_id, upgrade_id
    """).fetchall():
        grain, fuel, building, upgrade, label, hp, applicable, weighted, unweighted, signed, absolute = row
        for scope in dict.fromkeys(("all", "heat_pump" if hp else "non_heat_pump", label, str(upgrade))):
            for applicability in ("all", "applicable" if applicable else "nonapplicable"):
                slices[grain, fuel, scope, applicability].append((building, weighted, unweighted, signed, absolute))
    rng = np.random.default_rng(SEED)
    correlations, groups = [], []
    for (grain, fuel, scope, applicability), data in sorted(slices.items()):
        ids, weighted, unweighted, signed, absolute = np.asarray(data).T
        for method, coverage in (("weighted", weighted), ("unweighted", unweighted)):
            # Stabilize ties and exact bin boundaries affected by floating-point sums.
            coverage = np.clip(np.round(coverage, 12), 0, 1)
            key = dict(grain=grain, fuel=fuel, upgrade_scope=scope, applicability=applicability, method=method)
            rho = spearman(coverage, absolute)
            ci = (None, None)
            if grain == "building" and scope in ("heat_pump", "non_heat_pump"):
                ci = cluster_spearman(ids, coverage, absolute, rng)
            correlations.append(dict(**key, observations=len(ids), buildings=len(np.unique(ids)),
                                     spearman_rho=rho, rho_ci95_low=ci[0], rho_ci95_high=ci[1]))
            bins = np.where(coverage == 0, 0, np.digitize(coverage, [0.25, 0.50, 0.75]) + 1)
            for index, label in enumerate(BINS):
                mask = bins == index
                ae = absolute[mask]
                ci = cluster_mae(ids[mask], ae, rng)
                groups.append(dict(**key, coverage_group=label, observations=len(ae),
                                   buildings=len(np.unique(ids[mask])),
                                   mae_pp=ae.mean() if len(ae) else None,
                                   median_absolute_error_pp=np.median(ae) if len(ae) else None,
                                   signed_mean_error_pp=signed[mask].mean() if len(ae) else None,
                                   mae_ci95_low=ci[0], mae_ci95_high=ci[1]))
    return correlations, groups


def compare_archive(con, archived):
    by_id = {int(row["upgrade_id"]): row for row in archived if row["k"] == "20"}
    rows = []
    for upgrade, n, reduction, mae in con.sql("""
        select upgrade_id, count(*), avg(actual_savings_pct), avg(absolute_error_pp)
        from building_errors group by 1 order by 1
    """).fetchall():
        prior = by_id[upgrade]
        rows.append(dict(upgrade_id=upgrade, observations=n,
                         reconstructed_actual_savings_pct=reduction,
                         archived_actual_savings_pct=float(prior["mean_actual_reduction_pct"]),
                         reconstructed_mae_pp=mae, archived_mae_pp=float(prior["mae_pp"]),
                         mae_delta_pp=mae - float(prior["mae_pp"]),
                         matches_archive_precision=round(mae, 2) == float(prior["mae_pp"])
                         and round(reduction, 1) == float(prior["mean_actual_reduction_pct"])))
    write_csv("archive_comparison", rows)
    return sum(row["matches_archive_precision"] for row in rows)


def structural_outputs(con):
    # A dimensionless denominator share is comparable across targets and weight scales.
    # The tenfold ratio flag describes amplification independently of the share threshold.
    con.execute(f"""
        create temp view structural_flags as
        select *, baseline_kwh > 0 and pooled_baseline_energy_share > 0
             and pooled_baseline_energy_share < {SMALL_SHARE} as small_positive_denominator,
             baseline_kwh > 0 and fuel_ratio >= 10 as amplification_10x
        from fuel_errors
    """)
    export_query(con, "structural_cases", """
        select * from structural_flags
        where new_fuel_use or small_positive_denominator or amplification_10x
        order by held_out_id, upgrade_id, fuel
    """)
    export_query(con, "structural_summary", """
        select upgrade_id, upgrade_class, is_heat_pump, fuel, count(*) as observations,
               count(*) filter (where baseline_kwh = 0) as zero_baseline_observations,
               count(*) filter (where new_fuel_use) as new_fuel_cases,
               count(distinct held_out_id) filter (where new_fuel_use) as new_fuel_buildings,
               sum(actual_retrofit_kwh) filter (where new_fuel_use) as new_fuel_actual_kwh,
               sum(signed_error_kgco2e) filter (where new_fuel_use) as new_fuel_missed_kgco2e,
               count(*) filter (where baseline_kwh > 0 and zero_support) as zero_denominator_cases,
               count(*) filter (where small_positive_denominator) as small_positive_denominator_cases,
               count(*) filter (where amplification_10x) as amplification_10x_cases,
               max(fuel_ratio) filter (where small_positive_denominator) as small_denominator_max_ratio,
               avg(absolute_error_pp) filter (where small_positive_denominator) as small_denominator_mae_pp
        from structural_flags group by all order by upgrade_id, fuel
    """)


def figures(con, groups):
    colors = {"heat_pump": "#007C83", "non_heat_pump": "#8159A4"}
    fig, axes = plt.subplots(1, 2, figsize=(10, 4), sharey=True, layout="constrained")
    for ax, applicability in zip(axes, ("all", "applicable")):
        for offset, (scope, color) in zip((-0.12, 0.12), colors.items()):
            chosen = [row for row in groups if row["grain"] == "building" and row["method"] == "weighted"
                      and row["applicability"] == applicability and row["upgrade_scope"] == scope]
            for i, row in enumerate(chosen):
                if row["observations"] == 0:
                    continue
                x, y = i + offset, row["mae_pp"]
                low, high = row["mae_ci95_low"], row["mae_ci95_high"]
                if low is not None:
                    ax.vlines(x, low, high, color=color, alpha=0.65)
                ax.scatter(x, y, color=color, label=scope.replace("_", " ") if i == len(BINS)-1 else None)
                ax.annotate(f'{row["buildings"]}', (x, y), xytext=(0, 6), textcoords="offset points",
                            ha="center", fontsize=8, color=color)
        ax.set(title="All simulated outcomes" if applicability == "all" else "Applicable outcomes",
               xticks=range(len(BINS)), xticklabels=BINS, xlabel="Emissions-weighted fuel coverage")
        ax.grid(axis="y", alpha=0.2)
    axes[0].set_ylabel("Mean absolute emissions error (pp)")
    axes[0].legend(frameon=False)
    fig.suptitle("LOO error by fuel coverage · labels show unique buildings")
    fig.savefig(OUT / "coverage_groups.svg", metadata={"Date": None})
    plt.close(fig)

    data = con.sql("""
        select fuel, weighted_coverage, avg(absolute_error_pp) as mae_pp
        from fuel_errors
        where is_heat_pump and held_out_applicable and baseline_kwh > 0
        group by fuel, weighted_coverage, held_out_id order by fuel, weighted_coverage, held_out_id
    """).fetchall()
    fig, axes = plt.subplots(1, len(FUELS), figsize=(12, 3.4), sharex=True, sharey=True, layout="constrained")
    for ax, fuel in zip(axes, FUELS):
        points = [(coverage, mae) for name, coverage, mae in data if name == fuel]
        x, y = zip(*points) if points else ([], [])
        ax.scatter(np.array(x) * 100, y, s=12, alpha=0.45, color=colors["heat_pump"], edgecolors="none")
        ax.set(title=fuel.replace("_", " ").title(), xticks=[0, 50, 100])
        ax.grid(alpha=0.2)
    axes[0].set_ylabel("Mean absolute fuel error (pp)")
    fig.supxlabel("Weighted coverage of baseline fuel (%)")
    fig.suptitle("Applicable heat pump upgrades · mean error per building and fuel")
    fig.savefig(OUT / "heat_pump_fuel_errors.svg", metadata={"Date": None})
    plt.close(fig)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--database", type=Path, default=DEFAULT_DATABASE)
    parser.add_argument("--reference-dir", type=Path, default=REFERENCE)
    args = parser.parse_args()
    archived = read_csv(args.reference_dir / "loo_by_upgrade.csv")
    with duckdb.connect(str(args.database), read_only=True, config={"threads": 1}) as con:
        database_sha256 = snapshot_sha256(args.database)
        snapshot = materialize(con, archived)
        checks = verify(con)
        OUT.mkdir(parents=True, exist_ok=True)
        for table, order in {
            "upgrade_scope": "upgrade_id", "fuel_factors": "fuel",
            "selected_neighbors": "held_out_id, match_rank", "building_coverage": "held_out_id",
            "fuel_coverage": "held_out_id, fuel", "building_errors": "held_out_id, upgrade_id",
            "fuel_errors": "held_out_id, upgrade_id, fuel",
        }.items():
            export_query(con, table, f"select * from {table} order by {order}")
        matching = compare_archive(con, archived)
        export_query(con, "upgrade_list_comparison", """
            select 'archived_23' as upgrade_list, count(distinct e.upgrade_id) as upgrades,
                   count(*) as observations, avg(absolute_error_pp) as mae_pp
            from building_errors e
            union all
            select 'archived_intersect_local', count(distinct e.upgrade_id), count(*), avg(absolute_error_pp)
            from building_errors e join upgrade_scope s using (upgrade_id)
            where s.in_local_decision_options
            order by upgrade_list
        """)
        export_query(con, "baseline_summary", """
            select case when grouping(is_heat_pump)=1 then 'all'
                     when is_heat_pump then 'heat_pump' else 'non_heat_pump' end as upgrade_scope,
                   case when grouping(held_out_applicable)=1 then 'all'
                     when held_out_applicable then 'applicable' else 'nonapplicable' end as applicability,
                   count(*) as observations, count(distinct held_out_id) as buildings,
                   avg(absolute_error_pp) as mae_pp, median(absolute_error_pp) as median_absolute_error_pp,
                   quantile_cont(absolute_error_pp, 0.9) as p90_ae_pp,
                   avg(signed_error_pp) as signed_mean_error_pp, avg(absolute_error_kg_sqft) as mae_kg_sqft
            from building_errors group by cube(is_heat_pump, held_out_applicable) order by 1, 2
        """)
        structural_outputs(con)
        correlations, groups = evaluate(con)
        write_csv("spearman", correlations)
        write_csv("coverage_groups", groups)
        figures(con, groups)
        archive_k = next(row for row in read_csv(args.reference_dir / "loo_k_summary.csv")
                         if row["k"] == "20")
        report = dict(settings=SETTINGS, pinned_upgrades=UPGRADES, local_decision_upgrades=snapshot,
                      database_sha256=database_sha256,
                      export_sha256={f"{table}.csv": sha256(OUT / f"{table}.csv")
                                     for table in PARITY_EXPORTS},
                      archived_only_upgrades=sorted(set(UPGRADES) - set(snapshot)),
                      local_only_upgrades=sorted(set(snapshot) - set(UPGRADES)),
                      archived_k20=archive_k, upgrades_matching_archive_precision=matching,
                      bootstrap=dict(draws=DRAWS, seed=SEED, minimum_clusters=MIN_CLUSTERS),
                      small_positive_denominator_share=SMALL_SHARE, failed_rows_by_check=checks)
        (OUT / "verification.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"Passed {len(checks)} integrity checks. Archive agreement: {matching}/{len(UPGRADES)} upgrades.")
    print(OUT)


if __name__ == "__main__":
    main()
