-- Each var("match_property_types") office's mixed-use share: the floor area that is neither
-- office nor parking, over its listed non-parking floor area. Report 2's mixed-use CDF
-- (report/2/make_berdo_figures.py). Writes analysis_outputs/office_mixed_use.csv.
-- Grain: office building.
{{ config(post_hook="{{ export_csv('office_mixed_use.csv', 'other_share, berdo_id') }}") }}

{%- set office_types -%}
    ({%- for t in var("match_property_types") %}'{{ t }}'{{ ", " if not loop.last }}{% endfor -%})
{%- endset %}

with offices as (
    select berdo_id
    from {{ ref('stg_berdo__buildings') }}
    where berdo_id is not null and property_type in {{ office_types }}
),

shares as (
    select
        berdo_id,
        1 - coalesce(sum(non_parking_gfa_share) filter (
            where property_type in {{ office_types }}
        ), 0) as other_share
    from {{ ref('int_berdo_building_property_types') }}
    group by berdo_id
)

select
    o.berdo_id,
    -- shares of exactly zero can come out as tiny float residue from the window sums
    case when s.other_share < 1e-9 then 0.0 else s.other_share end as other_share
from offices as o
left join shares as s using (berdo_id)
