"""Verify a rebuilt LOO database and summarize the production and missing-story results."""

import argparse
from collections import Counter
import csv
import json
from pathlib import Path

import duckdb
import yaml

DBT = Path(__file__).resolve().parents[2]
NODES = ("buildings", "groups", "berdo_audit", "prediction_details")
FUELS = ("electricity", "natural_gas", "oil_propane", "district_heating", "district_cooling")
EXPORT_COUNTS = {
    "loo_k_summary.csv": 26,
    "loo_by_upgrade.csv": 92,
    "loo_tests.csv": 3,
    "loo_residuals.csv": 14214,
    "weighted_district/summary.csv": 96,
    "weighted_district/bootstrap.csv": 18,
}
ARCHIVES = {
    "loo_k_summary.csv": "report/3/data/loo_k_summary.csv",
    "loo_by_upgrade.csv": "dbt/analysis_outputs/loo_by_upgrade.csv",
    "loo_tests.csv": "dbt/analysis_outputs/loo_tests.csv",
    "weighted_district/summary.csv": "report/3/data/matching_validation.csv",
    "weighted_district/bootstrap.csv": "dbt/analysis_outputs/weighted_district/bootstrap.csv",
}


def verify_build(dbt, target, upstream, compare_archives):
    results = json.loads((target / "run_results.json").read_text(encoding="utf-8"))
    tests = Counter(row["status"] for row in results["results"] if row["unique_id"].startswith("test."))
    if tests != {"pass": 62}:
        raise ValueError(f"Expected 62 passing tests from the targeted build, got {tests}")
    for name, count in EXPORT_COUNTS.items():
        with (upstream / name).open(encoding="utf-8", newline="") as stream:
            rows = sum(1 for _ in csv.DictReader(stream))
        if rows != count:
            raise ValueError(f"{name}: expected {count} rows, got {rows}")
    if not compare_archives:
        return {}
    return {
        name: (upstream / name).read_bytes() == (dbt.parent / archive).read_bytes()
        for name, archive in ARCHIVES.items()
    }


def load_analyses(con, compiled):
    files = {name: list(compiled.rglob(f"matching_eval_{name}.sql")) for name in NODES}
    for name, matches in files.items():
        if len(matches) != 1:
            raise ValueError(f"Compile matching_eval_{name} first, found {len(matches)} SQL files")
        sql = matches[0].read_text(encoding="utf-8-sig").strip().rstrip(";")
        con.execute(f"create temp table {name} as {sql}")


def verify_predictions(con, upgrades, settings):
    build_settings = con.sql("""
        select distinct match_weighting, match_district_rule, max(match_rank) over ()
        from int_berdo_comstock_matches
    """).fetchall()
    if build_settings != [settings]:
        raise ValueError(f"Built matching settings differ from the compiled analysis: {build_settings}")
    grid = con.sql("""
        select weighting, district_rule, k, count(distinct held_out_id),
               count(*), count(distinct (held_out_id, upgrade_id)),
               list(distinct upgrade_id order by upgrade_id), avg(err_pp)
        from analysis_loo_errors group by 1, 2, 3
    """).fetchall()
    if len(grid) != 101 or any(row[3:7] != (618, 14214, 14214, upgrades) for row in grid):
        raise ValueError("The LOO configuration grid differs from the accepted 618 by 23 grid")
    MAE = {(w, d): value for w, d, k, *_, value in grid if k == "20"}
    expected_mae = {("inverse_distance", True): 6.6502, ("unweighted", True): 6.727,
                    ("inverse_distance", False): 6.680}
    for key, expected in expected_mae.items():
        if abs(MAE[key] - expected) > 0.0005:
            raise ValueError(f"k=20 MAE differs for {key}: {MAE[key]}")
    parity = con.sql("""
        select arm, count(*), count(distinct (held_out_id, upgrade_id)),
               count_if(neighbors <> 20 or ae_pp is null or applicability is null),
               max(abs(ae_pp - stored_ae_pp)), max(abs(pred_ghg - stored_pred_ghg)),
               max(abs(actual_ghg - stored_actual_ghg))
        from prediction_details group by 1 order by 1
    """).fetchall()
    if [row[:4] for row in parity] != [("baseline", 14214, 14214, 0), ("no stories", 14214, 14214, 0)]:
        raise ValueError(f"Unexpected prediction grid: {parity}")
    if parity[0][4] > 1e-8 or max(parity[0][5:]) > 1e-6:
        raise ValueError(f"Reconstructed baseline diverges from stored predictions: {parity[0]}")
    print("k=20 MAE:", {f"{w}, district={d}": v for (w, d), v in MAE.items()})
    print("Baseline parity (rows, unique keys, invalid rows, max differences in pp and kg):", parity[0][1:])


def write_table(con, out, name, sql):
    relation = con.sql(sql)
    rows = relation.fetchall()
    with (out / f"{name}.csv").open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(relation.columns)
        writer.writerows(rows)
    return rows


def summarize_buildings(con, out, details):
    write_table(con, out, "building_distribution", """
        select count(*) as buildings, avg(mae_pp) as mean_pp, median(mae_pp) as median_pp,
               stddev_samp(mae_pp) as sd_pp, min(mae_pp) as min_pp,
               quantile_cont(mae_pp, [.05, .25, .75, .90, .95, .99]) as percentiles_pp,
               max(mae_pp) as max_pp
        from buildings
    """)
    write_table(con, out, "error_concentration", """
        with ranked as (
            select mae_pp, row_number() over (order by mae_pp desc, held_out_id) as r,
                   count(*) over () as n from buildings
        )
        select fraction, count_if(r <= ceil(fraction*n)) as buildings,
               sum(mae_pp) filter (where r <= ceil(fraction*n))/sum(mae_pp) as error_share
        from ranked cross join (values (.05), (.10), (.20)) t(fraction) group by 1 order by 1
    """)
    write_table(con, out, "groups", "select * from groups order by 1,2,3,4,5,6")
    write_table(con, out, "berdo_audit", "select * from berdo_audit order by 1")
    relationships = []
    for feature, stratum in (
        ("gfa_sqft", "heating_fuel"), ("gfa_sqft", "'all'"), ("year_built", "'all'"),
        ("stories", "'all'"), ("eui_kwh_sqft", "'all'"), ("mean_distance", "'all'"),
        ("mean_distance", "comstock_type"), ("fuel_coverage", "'all'"),
        ("fuel_coverage", "comstock_type"),
    ):
        for outcome in ("mae_pp", "applicable_hp_mae", "hp_mae", "other_mae"):
            relationships.append(f"""
                with ranked as (
                    select {stratum} as stratum, {feature} as x, {outcome} as y,
                           rank() over (partition by stratum order by x)
                               +(count(*) over (partition by stratum,x)-1)/2.0 as xr,
                           rank() over (partition by stratum order by y)
                               +(count(*) over (partition by stratum,y)-1)/2.0 as yr
                    from buildings where {feature} is not null and {outcome} is not null
                )
                select '{feature}' as feature, stratum, '{outcome}' as outcome,
                       count(*) as buildings, corr(xr,yr) as spearman
                from ranked group by 1,2,3
            """)
    write_table(con, out, "rank_relationships", " union all ".join(f"({q})" for q in relationships))
    if details:
        write_table(con, out, "top20", "select * from buildings order by mae_pp desc,held_out_id limit 20")


def summarize_fuels(con, out, details):
    con.execute("create temp view production as select * from prediction_details where arm='baseline'")
    write_table(con, out, "applicability", """
        select family, applicability, count(distinct held_out_id) as buildings,
               count(*) as predictions, avg(ae_pp) as mae_pp, avg(signed_pp) as bias_pp,
               avg(applicable_donors) as applicable_donors, avg(applicable_weight) as applicable_weight,
               avg(same_label_weight) as same_label_weight
        from production group by 1,2 order by 1,2
    """)
    write_table(con, out, "heat_pump_upgrades", """
        select upgrade_id, heating_fuel, applicability, count(*) as predictions,
               avg(ae_pp) as mae_pp, avg(signed_pp) as bias_pp,
               avg(applicable_weight) as applicable_weight, avg(same_label_weight) as same_label_weight,
               corr(applicable_weight,ae_pp) as applicability_error_correlation
        from production where family='heat pump'
        group by grouping sets ((upgrade_id,applicability),(upgrade_id,heating_fuel,applicability))
        order by 1,2,3
    """)
    fuel_selects = [f"""
        select held_out_id, upgrade_id, family, applicability, '{fuel}' as fuel, ae_pp,
               actual_{fuel}-base_{fuel} as actual_change_kwh,
               pred_{fuel}-base_{fuel} as predicted_change_kwh,
               signed_{fuel}_pp as signed_fuel_pp, base_{fuel}=0 and actual_{fuel}>0 as introduced,
               100*actual_{fuel}*factor_{fuel}/base_ghg as actual_fuel_pp
        from production
    """ for fuel in FUELS]
    con.execute("create temp view fuel_rows as " + " union all ".join(fuel_selects))
    write_table(con, out, "heat_pump_fuel_residuals", """
        select upgrade_id, applicability, fuel, count(*) as predictions,
               avg(actual_change_kwh) as actual_change_kwh,
               avg(predicted_change_kwh) as predicted_change_kwh, avg(signed_fuel_pp) as signed_fuel_pp
        from fuel_rows where family='heat pump'
        group by grouping sets ((upgrade_id,applicability,fuel),(applicability,fuel)) order by 1,2,3
    """)
    write_table(con, out, "new_fuel_summary", """
        with affected as (
            select held_out_id, upgrade_id, applicability, any_value(ae_pp) as ae_pp,
                   sum(actual_fuel_pp) as omitted_pp
            from fuel_rows where introduced group by 1,2,3
        )
        select applicability, count(distinct held_out_id) as buildings, count(*) as predictions,
               avg(ae_pp) as mae_pp, avg(omitted_pp) as mean_omitted_pp,
               max(omitted_pp) as max_omitted_pp, count_if(omitted_pp>=5) as omitted_ge_5pp,
               sum(ae_pp)/(select sum(ae_pp) from production) as share_absolute_error,
               sum(omitted_pp)/(select count(*) from production) as portfolio_mean_omitted_pp,
               (select count_if(electricity_kwh=0) from buildings) as zero_baseline_electricity
        from affected group by 1 order by 1
    """)
    write_table(con, out, "new_fuel_by_upgrade", """
        select upgrade_id, fuel, applicability, count(distinct held_out_id) as buildings,
               count(*) as predictions, avg(actual_change_kwh) as new_fuel_kwh,
               avg(actual_fuel_pp) as mean_omitted_pp
        from fuel_rows where introduced group by 1,2,3 order by 1,2,3
    """)
    if details:
        write_table(con, out, "new_fuel_cases", """
            select * from fuel_rows where introduced order by actual_fuel_pp desc,held_out_id,upgrade_id
        """)
        write_table(con, out, "top20_heat_pump_cases", """
            with worst as (select held_out_id,mae_pp from buildings order by mae_pp desc,held_out_id limit 20)
            select p.held_out_id,p.upgrade_id,p.heating_fuel,p.applicability,p.ae_pp,p.signed_pp,
                   p.applicable_donors,p.applicable_weight,p.same_label_weight,
                   f.fuel,f.actual_change_kwh,f.predicted_change_kwh,f.signed_fuel_pp
            from worst w join production p using (held_out_id)
            join fuel_rows f using (held_out_id,upgrade_id)
            where p.family='heat pump' order by w.mae_pp desc,p.ae_pp desc,p.held_out_id,p.upgrade_id,f.fuel
        """)


def summarize_stories(con, out, details):
    con.execute("""
        create temp table paired as
        select b.held_out_id,b.comstock_type,b.family,b.applicability,b.retained,
               count(*) as predictions, avg(b.ae_pp) as baseline, avg(n.ae_pp) as no_stories,
               avg(n.ae_pp-b.ae_pp) as delta
        from production b join prediction_details n using (held_out_id,upgrade_id)
        where n.arm='no stories'
        group by grouping sets ((b.held_out_id,b.comstock_type,b.retained),
            (b.held_out_id,b.comstock_type,b.retained,b.family),
            (b.held_out_id,b.comstock_type,b.retained,b.family,b.applicability))
    """)
    write_table(con, out, "missing_stories", """
        select coalesce(comstock_type,'all') as office_type,coalesce(family,'all') as family,
               coalesce(applicability::varchar,'all') as applicability,count(*) as buildings,
               sum(predictions) as predictions,
               sum(predictions*baseline)/sum(predictions) as baseline_mae,
               sum(predictions*no_stories)/sum(predictions) as no_stories_mae,
               avg(delta) as paired_mean_delta, median(delta) as paired_median_delta,
               count_if(delta>1e-8) as worsened,count_if(delta< -1e-8) as improved,
               count_if(abs(delta)<=1e-8) as tied
        from paired group by grouping sets ((family,applicability),(comstock_type,family,applicability))
        order by 1,2,3
    """)
    write_table(con, out, "missing_stories_neighbors", """
        select coalesce(comstock_type,'all') as office_type,count(*) as buildings,
               count_if(retained<20) as changed_sets,sum(20-retained) as replaced_slots,
               avg(retained) as mean_retained,median(retained) as median_retained
        from paired where family is null group by grouping sets ((comstock_type),()) order by 1
    """)
    all_buildings = con.sql("""
        select avg(baseline),avg(no_stories),count_if(delta>1e-8),count_if(delta< -1e-8),sum(20-retained)
        from paired where family is null
    """).fetchall()[0]
    if abs(all_buildings[1]-6.916246659663) > 1e-9 or all_buildings[2:] != (364,254,6285):
        raise ValueError(f"Missing-story sensitivity differs from the accepted run: {all_buildings}")
    print("Missing stories (baseline, ablated, worsened, improved, replaced slots):", all_buildings)
    if details:
        write_table(con, out, "missing_stories_pairs", """
            select * from paired order by family,applicability,abs(delta) desc,held_out_id
        """)


def render_distribution(con, out):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    errors = [row[0] for row in con.sql("select mae_pp from buildings").fetchall()]
    fig, ax = plt.subplots(figsize=(7.4, 4))
    ax.hist(errors, bins=range(0, 38, 2), edgecolor="white", color="#267b83")
    ax.set(xlabel="Building MAE across 23 upgrades (pp)", ylabel="Simulated offices")
    fig.tight_layout()
    fig.savefig(out / "building_mae.png", dpi=180)
    plt.close(fig)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dbt-dir", type=Path, default=DBT)
    parser.add_argument("--target-dir", type=Path, help="Target directory from the verified build")
    parser.add_argument("--compiled-dir", type=Path, help="Directory containing the four compiled analyses")
    parser.add_argument("--upstream-dir", type=Path, help="Directory containing dbt validation exports")
    parser.add_argument("--output-dir", type=Path)
    parser.add_argument("--compare-archives", action="store_true")
    parser.add_argument("--details", action="store_true")
    parser.add_argument("--figure", action="store_true")
    args = parser.parse_args()
    dbt = args.dbt_dir.resolve()
    target = args.target_dir or dbt / "target"
    compiled = args.compiled_dir or dbt / "target/matching_eval/compiled"
    upstream = args.upstream_dir or dbt / "analysis_outputs/matching_evaluation/upstream"
    out = args.output_dir or dbt / "analysis_outputs/matching_evaluation/summary"
    config = yaml.safe_load((dbt / "dbt_project.yml").read_text(encoding="utf-8"))["vars"]
    settings = config["match_weighting"], config["match_district_rule"], config["match_k"]
    if settings != ("inverse_distance", True, 20):
        raise ValueError(f"This verification targets the accepted production configuration: {settings}")
    archives = verify_build(dbt, target, upstream, args.compare_archives)
    print("62 dbt tests passed; six upstream export row counts matched.")
    if archives:
        print("Archived byte comparisons:", archives)
        if not all(archives.values()):
            raise ValueError("Archived comparison differs; inspect the upstream inputs and regenerated exports")
    with duckdb.connect(str(dbt / "ds5500.duckdb"), read_only=True,
                        config={"enable_external_access": False, "threads": 4}) as con:
        load_analyses(con, compiled)
        verify_predictions(con, sorted(config["package_upgrade_ids"]), settings)
        out.mkdir(parents=True, exist_ok=True)
        summarize_buildings(con, out, args.details)
        summarize_fuels(con, out, args.details)
        summarize_stories(con, out, args.details)
        if args.figure:
            render_distribution(con, out)
    print("Summary output:", out)


if __name__ == "__main__":
    main()
