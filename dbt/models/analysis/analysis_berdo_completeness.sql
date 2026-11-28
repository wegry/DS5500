-- Share of BERDO records reporting each field, for the var("match_property_types") offices
-- (pooled) and the four most common other building uses. Report 2's completeness heatmap
-- (report/2/make_berdo_figures.py). Writes analysis_outputs/berdo_completeness.csv.
-- Grain: building use.
{{ config(post_hook="{{ export_csv('berdo_completeness.csv', 'records desc, building_use') }}") }}

{%- set office_label = var("match_property_types") | join(" + ") %}
{%- set fields = [
    "gfa_sqft",
    "ghg_kgco2e",
    "reported_ghg_intensity_kgco2e_sqft",
    "compliance_standard_kgco2e_sqft",
    "site_energy_kwh",
    "reported_site_eui_kbtu_sqft",
] %}

with typed as (
    select
        case
            when property_type in (
                {%- for t in var("match_property_types") %}'{{ t }}'{{ ", " if not loop.last }}{% endfor -%}
            ) then '{{ office_label }}'
            else property_type
        end as building_use,
        *
    from {{ ref('stg_berdo__buildings') }}
    where property_type is not null
),

-- the four most common other uses, next to the offices
uses as (
    (
        select building_use
        from typed
        where building_use <> '{{ office_label }}'
        group by building_use
        order by count(*) desc, building_use
        limit 4
    )
    union all
    select '{{ office_label }}'
)

select
    building_use,
    count(*) as records,
    {%- for f in fields %}
    100.0 * count({{ f }}) / count(*) as pct_{{ f }}{{ "," if not loop.last }}
    {%- endfor %}
from typed
inner join uses using (building_use)
group by building_use
