-- Reported GHG emissions intensity of every var("match_property_types") office record, null
-- where it is missing. Report 2's intensity CDF (report/2/make_berdo_figures.py) plots the
-- non-negative ones. Writes analysis_outputs/office_ghg_intensity.csv.
-- Grain: BERDO office record.
{{ config(post_hook="{{ export_csv('office_ghg_intensity.csv', 'reported_ghg_intensity_kgco2e_sqft nulls last, berdo_id') }}") }}

select
    berdo_id,
    reported_ghg_intensity_kgco2e_sqft
from {{ ref('stg_berdo__buildings') }}
where property_type in (
    {%- for t in var("match_property_types") %}'{{ t }}'{{ ", " if not loop.last }}{% endfor -%}
)
