{% set fuels = ['electricity','natural_gas','oil_propane','district_heating','district_cooling'] %}
with outcomes as ({{ matching_eval_outcomes() }}),
pairs as (
    select *, {{ match_distance() }} as no_story_distance
    from (
        select held_out_id, neighbor_id, distance, rank_rule, rank_all,
               size_gap, eui_gap, fuel_share_gap, 0.0 as stories_gap
        from {{ ref('analysis_loo_neighbors') }}
        {% if var('match_district_rule') %}where district_agrees{% endif %}
    )
),
reranked as (
    select held_out_id, neighbor_id, no_story_distance as distance from pairs
    qualify row_number() over (partition by held_out_id order by no_story_distance, neighbor_id)
        <= {{ var('match_k') }}
),
neighbors as (
    select 'baseline' as arm, held_out_id, neighbor_id, distance from pairs
    where {{ 'rank_rule' if var('match_district_rule') else 'rank_all' }} <= {{ var('match_k') }}
    union all
    select 'no stories', held_out_id, neighbor_id, distance from reranked
),
weighted as (
    select *, {{ match_weight(var('match_weighting')) }} as w
    from neighbors
),
overlap as (
    select b.held_out_id, count(n.neighbor_id) as retained
    from neighbors b left join neighbors n
        on b.held_out_id = n.held_out_id and b.neighbor_id = n.neighbor_id and n.arm = 'no stories'
    where b.arm = 'baseline' group by 1
),
pool as (
    select n.arm, n.held_out_id, u.upgrade_id,
           count(*) as neighbors, count_if(u.applicability) as applicable_donors,
           sum(w * u.applicability::int) / sum(w) as applicable_weight,
           sum(w * (b.heating_fuel = h.heating_fuel)::int) / sum(w) as same_label_weight,
           {% for f in fuels %}
           coalesce(sum(w * u.{{ f }}_kwh) / nullif(sum(w * b.{{ f }}_kwh), 0), 1)
               as ratio_{{ f }}{{ ',' if not loop.last }}
           {% endfor %}
    from weighted n
    join {{ ref('int_comstock_models') }} b on b.comstock_id = n.neighbor_id and b.upgrade_id = 0
    join {{ ref('int_comstock_models') }} h on h.comstock_id = n.held_out_id and h.upgrade_id = 0
    join {{ ref('int_comstock_models') }} u on u.comstock_id = n.neighbor_id
    join outcomes o on o.held_out_id = n.held_out_id and o.upgrade_id = u.upgrade_id
    group by 1, 2, 3
),
factors as (
    select * replace (coalesce(district_cooling, electricity / 4) as district_cooling)
    from (
        select {% for f in fuels %}
            median({{ f }}_ghg_kgco2e / {{ f }}_kwh) filter (where {{ f }}_kwh > 0)
                as {{ f }}{{ ',' if not loop.last }}
        {% endfor %}
        from {{ ref('int_berdo_match_buildings') }}
    )
),
detail as (
    select p.* exclude ({% for f in fuels %}ratio_{{ f }}{{ ', ' if not loop.last }}{% endfor %}),
           o.comstock_type, o.heating_fuel, o.family, o.applicability, o.base_ghg,
           o.actual_ghg as stored_actual_ghg, o.pred_ghg as stored_pred_ghg,
           o.err_pp as stored_ae_pp, overlap.retained,
           {% for f in fuels %}
           h.{{ f }}_kwh as base_{{ f }}, u.{{ f }}_kwh as actual_{{ f }},
           h.{{ f }}_kwh * ratio_{{ f }} as pred_{{ f }}, ef.{{ f }} as factor_{{ f }}{{ ',' if not loop.last }}
           {% endfor %}
    from pool p join outcomes o using (held_out_id, upgrade_id)
    join overlap using (held_out_id)
    join {{ ref('int_comstock_models') }} h on h.comstock_id = p.held_out_id and h.upgrade_id = 0
    join {{ ref('int_comstock_models') }} u on u.comstock_id = p.held_out_id and u.upgrade_id = p.upgrade_id
    cross join factors ef
)
select *,
       {% for f in fuels %}
       100 * (actual_{{ f }} - pred_{{ f }}) * factor_{{ f }} / base_ghg as signed_{{ f }}_pp,
       {% endfor %}
       ({% for f in fuels %}actual_{{ f }} * factor_{{ f }}{{ ' + ' if not loop.last }}{% endfor %}) as actual_ghg,
       ({% for f in fuels %}pred_{{ f }} * factor_{{ f }}{{ ' + ' if not loop.last }}{% endfor %}) as pred_ghg,
       100 * (actual_ghg - pred_ghg) / base_ghg as signed_pp,
       abs(signed_pp) as ae_pp
from detail
