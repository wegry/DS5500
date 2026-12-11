{% macro matching_eval_outcomes() %}
select e.*, u.upgrade_name, u.applicability, b.heating_fuel, b.year_built, b.stories,
       b.eui_kwh_sqft,
       case when e.upgrade_id in (1, 2, 3, 4, 6, 7, 12, 15, 29, 55, 56, 57, 58)
           then 'heat pump' else 'other' end as family,
       100 * (e.actual_ghg - e.pred_ghg) / e.base_ghg as signed_pp
from {{ ref('analysis_loo_errors') }} e
join {{ ref('int_comstock_models') }} u
    on u.comstock_id = e.held_out_id and u.upgrade_id = e.upgrade_id
join {{ ref('int_comstock_models') }} b on b.comstock_id = e.held_out_id and b.upgrade_id = 0
where e.is_project_config and e.k = '{{ var("match_k") }}'
{% endmacro %}

{% macro matching_eval_buildings() %}
{% set fuels = ['electricity','natural_gas','oil_propane','district_heating','district_cooling'] %}
with outcomes as ({{ matching_eval_outcomes() }}),
weighted as (
    select held_out_id, neighbor_id, distance,
           {{ match_weight(var('match_weighting')) }} as w
    from {{ ref('analysis_loo_neighbors') }}
    where {{ 'rank_rule' if var('match_district_rule') else 'rank_all' }} <= {{ var('match_k') }}
),
coverage as (
    select held_out_id, avg(distance) as mean_distance,
        {% for fuel in fuels %}
        sum(w * (b.{{ fuel }}_kwh > 0)::int) / sum(w) as cover_{{ fuel }}{{ ',' if not loop.last }}
        {% endfor %}
    from weighted n join {{ ref('int_comstock_models') }} b
        on b.comstock_id = n.neighbor_id and b.upgrade_id = 0
    group by 1
),
profiles as (
    select held_out_id, comstock_type, heating_fuel, year_built, gfa_sqft, stories,
           eui_kwh_sqft, held_out_uses_district as district,
           count(*) as predictions, avg(err_pp) as mae_pp,
           avg(err_pp) filter (where family = 'heat pump' and applicability) as applicable_hp_mae,
           avg(err_pp) filter (where family = 'heat pump') as hp_mae,
           avg(err_pp) filter (where family = 'other') as other_mae
    from outcomes group by all
)
select p.*, c.* exclude (held_out_id),
       ({% for fuel in fuels %}b.{{ fuel }}_kwh * c.cover_{{ fuel }}{{ ' + ' if not loop.last }}{% endfor %})
       / ({% for fuel in fuels %}b.{{ fuel }}_kwh{{ ' + ' if not loop.last }}{% endfor %}) as fuel_coverage,
       b.natural_gas_kwh, b.oil_propane_kwh, b.electricity_kwh,
       b.district_heating_kwh, b.district_cooling_kwh
from profiles p join coverage c using (held_out_id)
join {{ ref('int_comstock_models') }} b on b.comstock_id = p.held_out_id and b.upgrade_id = 0
{% endmacro %}
