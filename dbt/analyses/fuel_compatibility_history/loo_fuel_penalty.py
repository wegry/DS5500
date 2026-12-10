"""Evaluate an emissions-weighted fuel incompatibility penalty in ComStock LOO."""

import argparse
import csv
import json
from pathlib import Path

import duckdb
import numpy as np

from loo_fuel_coverage import (
    DEFAULT_DATABASE, DRAWS, FUELS, OUT, PARITY_EXPORTS, REFERENCE, SEED, SETTINGS,
    materialize, plt, read_csv, run_prediction, snapshot_sha256, verify, verify_coverage_exports,
)
from loo_fuel_reliance import PRIORITY, THRESHOLDS

DEST = OUT / "fuel_penalty"
LAMBDAS = (0, 0.25, 0.5, 1, 2)


def export(name, rows):
    with (DEST / f"{name}.csv").open("w", newline="", encoding="utf-8") as file:
        writer = csv.DictWriter(file, rows[0].keys(), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def load(con, query):
    data = con.sql(query).fetchnumpy()
    return np.rec.fromarrays(list(data.values()), names=list(data))


def candidates(con):
    con.execute("""
        create temp table candidate_penalties as
        select n.held_out_id, n.neighbor_id, n.distance as original_distance,
               sum(case when b.kwh <= 0 then h.baseline_emissions_share else 0 end) as penalty
        from ranked_neighbors n
        join fuel_coverage h on h.held_out_id = n.held_out_id
        join office_fuels b on b.comstock_id = n.neighbor_id and b.upgrade_id = 0 and b.fuel = h.fuel
        where n.rank_rule is not null
        group by all
    """)
    expected = con.sql("select count(*) from ranked_neighbors where rank_rule is not null").fetchall()[0][0]
    count, invalid = con.sql("""
        select count(*), count(*) filter (where not isfinite(penalty) or penalty not between 0 and 1.0000000001)
        from candidate_penalties
    """).fetchall()[0]
    if count != expected or invalid:
        raise ValueError("Candidate penalties do not cover the district-compatible candidate pool")
    return count


def select_neighbors(strength):
    # The same adjusted distance is used for both ranking and inverse-distance weighting.
    return f"""
        with adjusted as (
            select held_out_id, neighbor_id, original_distance + {strength} * penalty as distance
            from candidate_penalties
        )
        select held_out_id, neighbor_id,
               row_number() over (partition by held_out_id order by distance, neighbor_id) as match_rank,
               distance
        from adjusted
        qualify match_rank <= {SETTINGS["match_k"]}
    """


def baseline_parity(con):
    fields = {
        "selected_neighbors": ("held_out_id, neighbor_id, match_rank", ("distance", "match_weight")),
        "building_errors": ("held_out_id, upgrade_id",
                            ("actual_savings_pct", "predicted_savings_pct", "absolute_error_pp")),
        "fuel_errors": ("held_out_id, upgrade_id, fuel",
                        ("actual_retrofit_kwh", "predicted_retrofit_kwh", "absolute_error_pp")),
        "fuel_coverage": ("held_out_id, fuel", ("weighted_coverage", "weighted_baseline_kwh_sum")),
        "building_coverage": ("held_out_id", ("emissions_weighted_coverage", "effective_neighbor_count",
                                             "mean_matching_distance")),
        "fuel_factors": ("fuel", ("factor_kgco2e_per_kwh",)),
    }
    report = {}
    for table, (keys, columns) in fields.items():
        errors = " or ".join(
            f"abs(c.{name}-b.{name}) > 1e-9 * greatest(1, abs(b.{name}))" for name in columns
        )
        first_key = keys.split(",")[0]
        rows, mismatches = con.execute(f"""
            select count(*), count(*) filter (where c.{first_key} is null or b.{first_key} is null or {errors})
            from {table} c full join read_csv_auto(?) b using ({keys})
        """, [str(OUT / f"{table}.csv")]).fetchall()[0]
        if mismatches:
            raise ValueError(f"Lambda zero differs from the frozen {table} export in {mismatches} rows")
        report[table] = {"rows": rows, "mismatches": mismatches}
    if report["building_errors"]["rows"] != 618 * 23:
        raise ValueError("The experiment requires the original 618 by 23 prediction cohort")
    return report


def paired_mean(ids, baseline, other):
    """Percentile bootstrap for an observation-weighted paired difference."""
    _, index = np.unique(ids, return_inverse=True)
    counts = np.bincount(index)
    if len(counts) < 10:
        return None, None
    diff = np.bincount(index, weights=other - baseline)
    sampled = np.random.default_rng(SEED).integers(len(counts), size=(DRAWS, len(counts)))
    return tuple(np.quantile(diff[sampled].sum(axis=1) / counts[sampled].sum(axis=1), [.025, .975]))


def metrics(strength, scope, ids, baseline, other):
    lo, hi = paired_mean(ids, baseline, other)
    med, p90 = np.quantile(other, [.5, .9])
    base_med, base_p90 = np.quantile(baseline, [.5, .9])
    return {"lambda": strength, **scope, "observations": len(ids), "buildings": len(np.unique(ids)),
            "mae": other.mean(), "baseline_mae": baseline.mean(), "delta_mae": (other - baseline).mean(),
            "delta_mae_ci95_low": lo, "delta_mae_ci95_high": hi, "median_ae": med,
            "delta_median_ae": med - base_med, "p90_ae": p90, "delta_p90_ae": p90 - base_p90}


def prediction_summaries(strength, baseline, other):
    rows = []
    hp, applicable = baseline["is_heat_pump"], baseline["held_out_applicable"]
    groups = [("all", "all", "all", np.ones(len(baseline), dtype=bool)),
              ("heat_pump", "all", "all", hp), ("heat_pump", "all", "applicable", hp & applicable),
              ("non_heat_pump", "all", "all", ~hp)]
    for field, group_type in (("upgrade_class", "family"), ("upgrade_id", "upgrade")):
        for value in np.unique(baseline[field]):
            mask = baseline[field] == value
            for label, selected in (("all", mask), ("applicable", mask & applicable)):
                if selected.any():
                    groups.append((group_type, value, label, selected))
    for group_type, label, applicable_label, mask in groups:
        rows.append(metrics(strength, dict(group_type=group_type, group=label, applicability=applicable_label),
                            baseline["held_out_id"][mask], baseline["absolute_error_pp"][mask],
                            other["absolute_error_pp"][mask]))
    # The balanced overall grid lets each sampled cluster carry exactly 23 outcomes.
    if strength:
        lhs = baseline["absolute_error_pp"].reshape(618, 23)
        rhs = other["absolute_error_pp"].reshape(618, 23)
        quantile_deltas = np.empty((DRAWS, 2))
        rng = np.random.default_rng(SEED)
        for i in range(DRAWS):
            selected = rng.integers(len(lhs), size=len(lhs))
            quantile_deltas[i] = np.quantile(rhs[selected], [.5, .9]) - np.quantile(lhs[selected], [.5, .9])
        intervals = np.quantile(quantile_deltas, [.025, .975], axis=0)
    else:
        intervals = np.zeros((2, 2))
    for row in rows:
        for i, label in enumerate(("median", "p90")):
            for j, bound in enumerate(("low", "high")):
                row[f"delta_{label}_ae_ci95_{bound}"] = intervals[j, i] if row["group_type"] == "all" else None
    return rows


def normalized_fuel_summaries(strength, baseline, other):
    rows = []
    for fuel in PRIORITY:
        for threshold, (kg, share) in THRESHOLDS.items():
            mask = ((baseline["fuel"] == fuel) & (baseline["baseline_kgco2e"] > 0)
                    & (baseline["baseline_kgco2e"] >= kg) & (baseline["baseline_emissions_share"] >= share))
            rows.append(metrics(strength, dict(fuel=fuel, threshold=threshold, min_kgco2e=kg, min_share=share),
                                baseline["held_out_id"][mask], baseline["absolute_fuel_error"][mask],
                                other["absolute_fuel_error"][mask]))
    return rows


def coverage_summaries(strength, baseline_fuel, fuel, baseline_building, building):
    rows = []
    for label in ("overall", *FUELS):
        if label == "overall":
            lhs, rhs = baseline_building, building
            key, zero_key = "emissions_weighted_coverage", "unsupported_baseline_fuels"
        else:
            mask = baseline_fuel["fuel"] == label
            lhs, rhs = baseline_fuel[mask], fuel[mask]
            key, zero_key = "weighted_coverage", "zero_support"
        a, b = lhs[key] * 100, rhs[key] * 100
        lo, hi = paired_mean(lhs["held_out_id"], a, b)
        rows.append({"lambda": strength, "fuel": label, "buildings": len(a), "mean_coverage_pct": b.mean(),
                     "delta_coverage_pp": (b - a).mean(), "delta_coverage_ci95_low": lo,
                     "delta_coverage_ci95_high": hi, "zero_support_count": rhs[zero_key].sum(),
                     "baseline_zero_support_count": lhs[zero_key].sum()})
    return rows


def matching_summary(strength, baseline, other):
    rows = []
    for field in ("mean_original_distance", "mean_matching_distance", "effective_neighbor_count",
                  "original_neighbor_overlap", "mean_penalty"):
        a, b = baseline[field].astype(float), other[field].astype(float)
        lo, hi = paired_mean(baseline["held_out_id"], a, b)
        rows.append({"lambda": strength, "metric": field, "buildings": len(a), "mean": b.mean(),
                     "delta": (b - a).mean(), "delta_ci95_low": lo, "delta_ci95_high": hi})
    return rows


def figures(errors, coverage):
    fig, ax = plt.subplots(figsize=(7.2, 3.8), layout="constrained")
    for name, color, predicate in (
        ("All upgrades", "#165A8A", lambda r: r["group_type"] == "all"),
        ("Applicable heat pumps", "#007C83", lambda r: r["group_type"] == "heat_pump" and r["applicability"] == "applicable"),
        ("Non-heat-pump upgrades", "#8159A4", lambda r: r["group_type"] == "non_heat_pump"),
    ):
        rows = [r for r in errors if predicate(r)]
        y = np.array([r["delta_mae"] for r in rows])
        ax.errorbar(range(len(rows)), y, yerr=np.maximum(0, [y - [r["delta_mae_ci95_low"] for r in rows],
                    [r["delta_mae_ci95_high"] for r in rows] - y]), marker="o", capsize=3, color=color, label=name)
    ax.axhline(0, color="#666666", lw=.8)
    ax.set(xlabel="Fuel penalty strength (λ)", ylabel="Change in MAE from λ = 0 (pp)",
           xticks=range(len(LAMBDAS)), xticklabels=LAMBDAS)
    ax.grid(axis="y", alpha=.2)
    ax.legend(frameon=False)
    fig.savefig(DEST / "paired_accuracy.svg", metadata={"Date": None})
    plt.close(fig)

    fig, ax = plt.subplots(figsize=(7.2, 3.8), layout="constrained")
    for fuel, label, color in (("overall", "Overall emissions-weighted", "#165A8A"),
                               ("natural_gas", "Natural gas", "#007C83"),
                               ("oil_propane", "Oil / propane", "#8159A4")):
        rows = [r for r in coverage if r["fuel"] == fuel]
        ax.plot(range(len(rows)), [r["mean_coverage_pct"] for r in rows], marker="o", color=color, label=label)
    ax.set(xlabel="Fuel penalty strength (λ)", ylabel="Mean weighted coverage (%)", ylim=(0, 103),
           xticks=range(len(LAMBDAS)), xticklabels=LAMBDAS)
    ax.grid(axis="y", alpha=.2)
    ax.legend(frameon=False)
    fig.savefig(DEST / "fuel_coverage.svg", metadata={"Date": None})
    plt.close(fig)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--database", type=Path, default=DEFAULT_DATABASE)
    parser.add_argument("--reference-dir", type=Path, default=REFERENCE)
    args = parser.parse_args()
    database_sha256 = verify_coverage_exports(PARITY_EXPORTS)
    outputs = {name: [] for name in ("prediction_accuracy", "normalized_fuel_error", "coverage", "matching")}
    checks = {}
    with duckdb.connect(str(args.database), read_only=True, config={"threads": 1}) as con:
        if snapshot_sha256(args.database) != database_sha256:
            raise ValueError("Penalty database differs from the coverage snapshot. Rerun coverage with the same --database.")
        materialize(con, read_csv(args.reference_dir / "loo_by_upgrade.csv"))
        count = candidates(con)
        con.execute("create temp table original_neighbors as select held_out_id, neighbor_id from selected_neighbors")
        for strength in LAMBDAS:
            run_prediction(con, select_neighbors(strength))
            checks[strength] = verify(con)
            if strength == 0:
                parity = baseline_parity(con)
            current = (
                load(con, "select * from building_errors order by held_out_id, upgrade_id"),
                load(con, """select held_out_id, upgrade_id, fuel, baseline_kgco2e, baseline_emissions_share,
                                    100 * absolute_error_kgco2e / nullif(baseline_kgco2e, 0) as absolute_fuel_error
                             from fuel_errors where is_heat_pump and held_out_applicable
                             and fuel in ('natural_gas', 'oil_propane') order by held_out_id, upgrade_id, fuel"""),
                load(con, "select * from fuel_coverage where baseline_kwh > 0 order by held_out_id, fuel"),
                load(con, "select * from building_coverage order by held_out_id"),
                load(con, """select n.held_out_id, avg(p.original_distance) as mean_original_distance,
                                    avg(p.penalty) as mean_penalty,
                                    count(o.neighbor_id) as original_neighbor_overlap,
                                    any_value(b.mean_matching_distance) as mean_matching_distance,
                                    any_value(b.effective_neighbor_count) as effective_neighbor_count
                             from selected_neighbors n join candidate_penalties p using (held_out_id, neighbor_id)
                             left join original_neighbors o using (held_out_id, neighbor_id)
                             join building_coverage b using (held_out_id) group by 1 order by 1"""),
            )
            if strength == 0:
                baseline = current
            for before, after, keys in zip(baseline, current, (
                ("held_out_id", "upgrade_id", "held_out_applicable"),
                ("held_out_id", "upgrade_id", "fuel", "baseline_kgco2e", "baseline_emissions_share"),
                ("held_out_id", "fuel", "baseline_kwh"), ("held_out_id",), ("held_out_id",),
            )):
                if any(not np.array_equal(before[key], after[key]) for key in keys):
                    raise ValueError(f"Pairing failed at lambda {strength} for {keys}")
            outputs["prediction_accuracy"].extend(prediction_summaries(strength, baseline[0], current[0]))
            outputs["normalized_fuel_error"].extend(normalized_fuel_summaries(strength, baseline[1], current[1]))
            outputs["coverage"].extend(coverage_summaries(strength, baseline[2], current[2], baseline[3], current[3]))
            outputs["matching"].extend(matching_summary(strength, baseline[4], current[4]))
            print(f"Verified and summarized lambda={strength}", flush=True)
    DEST.mkdir(parents=True, exist_ok=True)
    for name, rows in outputs.items():
        export(name, rows)
    figures(outputs["prediction_accuracy"], outputs["coverage"])
    (DEST / "verification.json").write_text(json.dumps(dict(
        lambdas=LAMBDAS, district_compatible_candidate_pairs=count, lambda_zero_parity=parity,
        failures_by_lambda=checks, bootstrap_draws=DRAWS, bootstrap_seed=SEED,
        database_sha256=database_sha256, independently_validated=False), indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
