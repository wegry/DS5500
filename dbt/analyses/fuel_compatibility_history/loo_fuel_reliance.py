"""Analyze fuel reliance using the existing LOO detail exports."""

import csv

import duckdb
import numpy as np

from loo_fuel_coverage import ERROR_EXPORTS, FUELS, OUT, plt, spearman, verify_coverage_exports

DEST = OUT / "fuel_reliance"
PRIORITY = ("natural_gas", "oil_propane")
THRESHOLDS = {
    "positive_only": (0, 0),
    "kg100_only": (100, 0),
    "primary": (100, 0.01),
    "strict": (1000, 0.05),
}
SHARE_EDGES = (0, .05, .15, .30, .60, 1.01)
MIN_BUILDINGS = 20
FUEL_LABEL = {"natural_gas": "Natural gas", "oil_propane": "Oil / propane"}


def export(name, rows):
    with (DEST / f"{name}.csv").open("w", newline="", encoding="utf-8") as file:
        writer = csv.DictWriter(file, rows[0].keys(), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def scopes(data):
    yield "all_heat_pumps", data
    for label in np.unique(data["upgrade_class"]):
        yield label, data[data["upgrade_class"] == label]


def clustered_slope(data, outcome, terms):
    """OLS with CR1 building-clustered sandwich standard errors."""
    y = data[outcome]
    _, clusters = np.unique(data["held_out_id"], return_inverse=True)
    n, g = len(y), len(np.unique(clusters))
    missing = dict(effect_pp=None, ci95_low=None, ci95_high=None, status="too_few_buildings")
    if g < MIN_BUILDINGS:
        return missing
    if np.ptp(data["coverage"]) < 1e-10:
        return dict(missing, status="constant_coverage")
    columns = [np.ones(n), data["coverage"] * 10]
    for term in terms:
        if term in ("upgrade_id", "comstock_type"):
            columns.extend((data[term] == category).astype(float) for category in np.unique(data[term])[1:])
        elif np.ptp(data[term]) > 1e-10:
            columns.append(data[term])
    x = np.column_stack(columns)
    beta, _, rank, _ = np.linalg.lstsq(x, y, rcond=None)
    if rank != x.shape[1] or n <= rank:
        return dict(missing, status="rank_deficient")
    residual = y - x @ beta
    scores = np.zeros((g, rank))
    np.add.at(scores, clusters, x * residual[:, None])
    bread = np.linalg.pinv(x.T @ x)
    correction = g / (g - 1) * (n - 1) / (n - rank)
    se = np.sqrt(correction * np.sum((scores @ bread[:, 1]) ** 2))
    return dict(effect_pp=beta[1], ci95_low=beta[1] - 1.96 * se,
                ci95_high=beta[1] + 1.96 * se, status="ok")


def correlation(data, x, y):
    if len(np.unique(data["held_out_id"])) < MIN_BUILDINGS:
        return None
    a, b = np.round(data[x], 12), data[y]
    return spearman(a, b)


def counts(data):
    return dict(observations=len(data), buildings=len(np.unique(data["held_out_id"])))


def fuel_analysis(fuels):
    reliance, comparisons, strata, regressions = [], [], [], []
    for fuel in FUELS:
        all_rows = fuels[fuels["fuel"] == fuel]
        positive = all_rows[all_rows["fuel_baseline"] > 0]
        _, indices = np.unique(positive["held_out_id"], return_index=True)
        unique_buildings = positive[indices]
        reliance.append(dict(fuel=fuel, **counts(unique_buildings),
                             applicable_upgrade_observations=len(positive),
                             zero_baseline_observations=len(all_rows)-len(positive),
                             zero_baseline_buildings=len(np.unique(all_rows["held_out_id"][all_rows["fuel_baseline"] == 0])),
                             coverage_min=unique_buildings["coverage"].min(),
                             coverage_max=unique_buildings["coverage"].max(),
                             share_median=np.median(unique_buildings["share"]),
                             rho_coverage_share=correlation(unique_buildings, "coverage", "share")))
        for threshold, (kg, share) in THRESHOLDS.items():
            kept = positive[(positive["fuel_baseline"] >= kg) & (positive["share"] >= share)]
            for scope, base in scopes(positive):
                data = kept if scope == "all_heat_pumps" else kept[kept["upgrade_class"] == scope]
                comparisons.append(dict(fuel=fuel, scope=scope, threshold=threshold,
                                        minimum_kgco2e=kg, minimum_share=share, **counts(data),
                                        excluded_positive_observations=len(base)-len(data),
                                        excluded_positive_buildings=counts(base)["buildings"]-counts(data)["buildings"],
                                        rho_total_normalized=correlation(data, "coverage", "total_error"),
                                        rho_fuel_normalized=correlation(data, "coverage", "fuel_error")))
                if fuel in PRIORITY and threshold in ("primary", "strict"):
                    for outcome in ("total_error", "fuel_error"):
                        for model, terms in (
                            ("unadjusted", ()),
                            ("fuel_share_only", ("share",)),
                            ("upgrade_office_distance", ("upgrade_id", "comstock_type", "mean_matching_distance")),
                            ("adjusted", ("share", "upgrade_id", "comstock_type", "mean_matching_distance")),
                        ):
                            regressions.append(dict(fuel=fuel, scope=scope, threshold=threshold,
                                                    outcome=outcome, model=model, **counts(data),
                                                    **clustered_slope(data, outcome, terms)))
            if threshold == "primary":
                # Report comparable strata on the same sample for both normalizations.
                for low, high in zip(SHARE_EDGES, SHARE_EDGES[1:]):
                    for scope, sample in scopes(kept):
                        group = sample[(sample["share"] >= low) & (sample["share"] < high)]
                        strata.append(dict(fuel=fuel, scope=scope, share_low=low, share_high=min(high, 1),
                                           **counts(group),
                                           rho_total_normalized=correlation(group, "coverage", "total_error"),
                                           rho_fuel_normalized=correlation(group, "coverage", "fuel_error")))
    export("coverage_and_reliance", reliance)
    export("normalization_sensitivity", comparisons)
    export("within_reliance", strata)
    export("fuel_regression", regressions)
    return regressions


def building_analysis(data):
    rows = []
    for scope, sample in scopes(data):
        rho = correlation(sample, "coverage", "total_error")
        for model, terms in (
            ("unadjusted", ()),
            ("upgrade_office_distance", ("upgrade_id", "comstock_type", "mean_matching_distance")),
            ("also_fuel_reliance", ("upgrade_id", "comstock_type", "mean_matching_distance",
                                    "gas_share", "oil_share", "district_heat_share", "district_cool_share")),
        ):
            rows.append(dict(scope=scope, model=model, **counts(sample), spearman_rho=rho,
                             **clustered_slope(sample, "total_error", terms)))
    export("building_family_regression", rows)


def figures(fuels, regressions):
    fig, axes = plt.subplots(1, 2, figsize=(8.4, 3.6), layout="constrained", sharey=True)
    for ax, fuel in zip(axes, PRIORITY):
        data = fuels[(fuels["fuel"] == fuel) & (fuels["fuel_baseline"] > 0)]
        _, idx = np.unique(data["held_out_id"], return_index=True)
        buildings = data[idx]
        ax.scatter(100 * buildings["coverage"], 100 * buildings["share"],
                   s=18, alpha=.55, color="#007C83", edgecolors="none")
        ax.set(title=f"{FUEL_LABEL[fuel]} · {len(buildings)} buildings", xlim=(-3, 103))
        ax.grid(alpha=.2)
    axes[0].set_ylabel("Share of baseline building emissions (%)")
    fig.supxlabel("Weighted fuel coverage (%)")
    fig.savefig(DEST / "coverage_and_reliance.svg", metadata={"Date": None})
    plt.close(fig)

    fig, axes = plt.subplots(1, 2, figsize=(8.6, 3.4), layout="constrained", sharey=True)
    for ax, outcome in zip(axes, ("total_error", "fuel_error")):
        rows = [r for r in regressions if r["scope"] == "all_heat_pumps"
                and r["threshold"] == "primary" and r["outcome"] == outcome and r["status"] == "ok"
                and r["model"] in ("unadjusted", "adjusted")]
        for row in rows:
            adjusted = row["model"] == "adjusted"
            y = PRIORITY.index(row["fuel"]) + (.13 if adjusted else -.13)
            color = "#007C83" if adjusted else "#84609C"
            ax.hlines(y, row["ci95_low"], row["ci95_high"], color=color)
            label = ("Adjusted" if adjusted else "Unadjusted") if row["fuel"] == PRIORITY[0] else None
            ax.scatter(row["effect_pp"], y, color=color, label=label, zorder=3)
        ax.axvline(0, color="#666666", lw=.8)
        ax.set(title="Share of building baseline" if outcome == "total_error" else "Share of fuel baseline",
               yticks=range(len(PRIORITY)), yticklabels=[FUEL_LABEL[f] for f in PRIORITY])
        ax.grid(axis="x", alpha=.2)
    axes[0].legend(frameon=False, loc="upper right")
    fig.supxlabel("Change in absolute error (pp) per 10 pp higher coverage")
    fig.savefig(DEST / "coverage_regression.svg", metadata={"Date": None})
    plt.close(fig)


def main():
    verify_coverage_exports(ERROR_EXPORTS)
    with duckdb.connect() as con:
        for name in ERROR_EXPORTS:
            con.read_csv(str(OUT / f"{name}.csv")).create_view(name)
        checks = con.sql("""
            select count(*), count(distinct (f.held_out_id, f.upgrade_id, f.fuel)),
                   max(abs(f.absolute_error_pp - 100*f.absolute_error_kgco2e/b.baseline_kgco2e)),
                   max(abs(f.baseline_emissions_share - f.baseline_kgco2e/b.baseline_kgco2e)),
                   max(abs(f.absolute_error_pp - 100*f.absolute_error_kgco2e
                           / nullif(f.baseline_kgco2e,0)*f.baseline_emissions_share))
            from fuel_errors f join building_errors b using (held_out_id, upgrade_id)
        """).fetchall()[0]
        source = con.sql("select count(*) from fuel_errors").fetchall()[0][0]
        if source != checks[0] or checks[0] != checks[1] or max(checks[2:]) > 1e-8:
            raise ValueError(f"Normalization or join verification failed: {checks}")
        fuels = con.sql("""
            select f.held_out_id, f.upgrade_id, f.fuel, f.upgrade_class, b.comstock_type,
                   b.mean_matching_distance, f.weighted_coverage as coverage, f.baseline_emissions_share as share,
                   f.baseline_kgco2e as fuel_baseline, f.absolute_error_pp as total_error,
                   100*f.absolute_error_kgco2e/nullif(f.baseline_kgco2e,0) as fuel_error
            from fuel_errors f join building_errors b using (held_out_id, upgrade_id)
            where f.is_heat_pump and f.held_out_applicable
            order by f.held_out_id, f.upgrade_id, f.fuel
        """).fetchnumpy()
        building = con.sql("""
            with reliance as (
                select held_out_id, upgrade_id,
                       max(share) filter (where fuel='natural_gas') as gas_share,
                       max(share) filter (where fuel='oil_propane') as oil_share,
                       max(share) filter (where fuel='district_heating') as district_heat_share,
                       max(share) filter (where fuel='district_cooling') as district_cool_share
                from (select *, baseline_emissions_share as share from fuel_errors)
                where is_heat_pump and held_out_applicable group by 1, 2
            )
            select b.held_out_id, b.upgrade_id, b.upgrade_class, b.comstock_type,
                   b.mean_matching_distance, b.emissions_weighted_coverage as coverage,
                   b.absolute_error_pp as total_error, r.* exclude (held_out_id, upgrade_id)
            from building_errors b join reliance r using (held_out_id, upgrade_id)
            order by b.held_out_id, b.upgrade_id
        """).fetchnumpy()
    DEST.mkdir(parents=True, exist_ok=True)
    export("normalization_verification", [dict(fuel_rows=checks[0], distinct_fuel_rows=checks[1],
         max_total_error_difference_pp=checks[2], max_share_difference=checks[3],
         max_error_times_share_difference_pp=checks[4])])
    fuels = np.rec.fromarrays(list(fuels.values()), names=list(fuels))
    building = np.rec.fromarrays(list(building.values()), names=list(building))
    for data, fields in ((fuels, ("total_error", "share", "coverage", "mean_matching_distance")),
                         (building, ("total_error", "coverage", "mean_matching_distance",
                                     "gas_share", "oil_share", "district_heat_share", "district_cool_share"))):
        if any(not np.isfinite(data[field]).all() for field in fields):
            raise ValueError("A required outcome or covariate is missing or nonfinite")
    if not np.isfinite(fuels["fuel_error"][fuels["fuel_baseline"] > 0]).all():
        raise ValueError("Fuel-normalized errors must be finite for positive baselines")
    regressions = fuel_analysis(fuels)
    building_analysis(building)
    figures(fuels, regressions)
    print(f"Verified {source:,} fuel residuals and wrote reliance diagnostics to {DEST}")


if __name__ == "__main__":
    main()
