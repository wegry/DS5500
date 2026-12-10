{% if selection is none %}
create temp view ranked_neighbors as
{{ loo_neighbors }};

create or replace temp table selected_neighbors as
select held_out_id, neighbor_id, rank_rule as match_rank, distance,
       {{ match_weight(var("match_weighting")) }} as match_weight
from ranked_neighbors
where rank_rule <= {{ var("match_k") }};
{% else %}
create or replace temp table selected_neighbors as
select *, {{ match_weight(var("match_weighting")) }} as match_weight
from ({{ selection }});
{% endif %}

create or replace temp table office_energy as
select m.*
from int_comstock_models m
where m.comstock_id in (select held_out_id from selected_neighbors)
  and (m.upgrade_id = 0 or m.upgrade_id in (select upgrade_id from upgrade_scope));

create or replace temp table fuel_factors as
with factors as (
    select
        {% for f in fuels %}
        median({{ f }}_ghg_kgco2e / {{ f }}_kwh)
            filter (where {{ f }}_kwh > 0) as {{ f }}{{ "," if not loop.last }}
        {% endfor %}
    from int_berdo_match_buildings
)
select fuel, factor_kgco2e_per_kwh
from (select * replace (coalesce(district_cooling, electricity / 4) as district_cooling)
      from factors)
unpivot include nulls (factor_kgco2e_per_kwh for fuel in ({{ fuels | join(", ") }}));

create or replace temp table office_fuels as
select comstock_id, upgrade_id, applicability, fuel, kwh
from office_energy
cross join lateral (values
    {% for f in fuels %}('{{ f }}', {{ f }}_kwh){{ "," if not loop.last }}{% endfor %}
) as f(fuel, kwh);

create or replace temp table neighbor_summary as
select held_out_id, count(*) as neighbor_count, sum(match_weight) as total_weight,
       sum(match_weight)^2 / sum(match_weight^2) as effective_neighbor_count,
       avg(distance) as mean_matching_distance
from selected_neighbors
group by held_out_id;

create or replace temp table baseline_support as
select n.held_out_id, b.fuel, count(*) as neighbor_count,
       count(*) filter (where b.kwh > 0) as fuel_using_neighbors,
       sum(case when b.kwh > 0 then n.match_weight else 0 end) / sum(n.match_weight)
           as weighted_coverage,
       count(*) filter (where b.kwh > 0)::double / count(*) as unweighted_coverage,
       sum(n.match_weight * b.kwh) as weighted_baseline_kwh_sum,
       sum(n.match_weight * b.kwh) / sum(n.match_weight) as weighted_mean_baseline_kwh
from selected_neighbors n
join office_fuels b on b.comstock_id = n.neighbor_id and b.upgrade_id = 0
group by n.held_out_id, b.fuel;

create or replace temp table fuel_coverage as
with held_baseline as (
    select b.comstock_id as held_out_id, b.fuel, b.kwh as baseline_kwh,
           b.kwh * f.factor_kgco2e_per_kwh as baseline_kgco2e
    from office_fuels b join fuel_factors f using (fuel)
    where b.upgrade_id = 0
)
select h.*, h.baseline_kgco2e / sum(h.baseline_kgco2e) over (partition by h.held_out_id)
           as baseline_emissions_share,
       s.* exclude (held_out_id, fuel),
       s.weighted_baseline_kwh_sum = 0 as zero_support
from held_baseline h join baseline_support s using (held_out_id, fuel);

create or replace temp table building_coverage as
select c.held_out_id, e.comstock_type, e.heating_fuel, e.gfa_sqft,
       sum(c.baseline_kgco2e) as baseline_kgco2e,
       sum(c.baseline_emissions_share * c.weighted_coverage) as emissions_weighted_coverage,
       sum(c.baseline_emissions_share * c.unweighted_coverage) as emissions_unweighted_coverage,
       count(*) filter (where c.baseline_kwh > 0 and c.zero_support) as unsupported_baseline_fuels,
       n.* exclude (held_out_id)
from fuel_coverage c
join neighbor_summary n using (held_out_id)
join office_energy e on e.comstock_id = c.held_out_id and e.upgrade_id = 0
group by all;

create or replace temp table pooled_retrofits as
select n.held_out_id, u.upgrade_id, u.fuel, count(*) as prediction_neighbor_count,
       sum(n.match_weight) as prediction_weight_sum,
       sum(n.match_weight * b.kwh) as prediction_baseline_kwh_sum,
       sum(n.match_weight * u.kwh) as weighted_retrofit_kwh_sum,
       sum(n.match_weight * u.applicability::int) / sum(n.match_weight)
           as weighted_neighbor_applicability,
       coalesce(weighted_retrofit_kwh_sum / nullif(prediction_baseline_kwh_sum, 0), 1)
           as fuel_ratio
from selected_neighbors n
join office_fuels b on b.comstock_id = n.neighbor_id and b.upgrade_id = 0
join office_fuels u on u.comstock_id = n.neighbor_id and u.fuel = b.fuel and u.upgrade_id <> 0
group by n.held_out_id, u.upgrade_id, u.fuel;

create or replace temp table fuel_errors as
select p.*, s.upgrade_name, s.upgrade_class, s.is_heat_pump,
       h.applicability as held_out_applicable,
       c.* exclude (held_out_id, fuel), f.factor_kgco2e_per_kwh,
       h.kwh as actual_retrofit_kwh, c.baseline_kwh * p.fuel_ratio as predicted_retrofit_kwh,
       (actual_retrofit_kwh - predicted_retrofit_kwh) * f.factor_kgco2e_per_kwh
           as signed_error_kgco2e,
       abs(signed_error_kgco2e) as absolute_error_kgco2e,
       100 * signed_error_kgco2e / e.baseline_kgco2e as signed_error_pp,
       abs(signed_error_pp) as absolute_error_pp,
       c.baseline_kwh = 0 and h.kwh > 0 as new_fuel_use,
       c.weighted_baseline_kwh_sum / sum(c.weighted_baseline_kwh_sum) over (
           partition by p.held_out_id, p.upgrade_id) as pooled_baseline_energy_share
from pooled_retrofits p
join fuel_coverage c using (held_out_id, fuel)
join building_coverage e using (held_out_id)
join fuel_factors f using (fuel)
join upgrade_scope s using (upgrade_id)
join office_fuels h on h.comstock_id = p.held_out_id and h.upgrade_id = p.upgrade_id
                   and h.fuel = p.fuel;

create or replace temp table building_errors as
with totals as (
    select held_out_id, upgrade_id, upgrade_name, upgrade_class, is_heat_pump,
           held_out_applicable, min(weighted_neighbor_applicability) as weighted_neighbor_applicability,
           sum(actual_retrofit_kwh * factor_kgco2e_per_kwh) as actual_retrofit_kgco2e,
           sum(predicted_retrofit_kwh * factor_kgco2e_per_kwh) as predicted_retrofit_kgco2e
    from fuel_errors group by all
)
select t.*, c.* exclude (held_out_id),
       c.baseline_kgco2e - actual_retrofit_kgco2e as actual_savings_kgco2e,
       c.baseline_kgco2e - predicted_retrofit_kgco2e as predicted_savings_kgco2e,
       100 * actual_savings_kgco2e / c.baseline_kgco2e as actual_savings_pct,
       100 * predicted_savings_kgco2e / c.baseline_kgco2e as predicted_savings_pct,
       predicted_savings_pct - actual_savings_pct as signed_error_pp,
       abs(signed_error_pp) as absolute_error_pp,
       abs(actual_retrofit_kgco2e - predicted_retrofit_kgco2e) / c.gfa_sqft as absolute_error_kg_sqft
from totals t join building_coverage c using (held_out_id);
