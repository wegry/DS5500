-- The sample sizes Report 2 quotes beside its BERDO data figures, the disclosure's record
-- count (Presentation 3's cohort slide), plus the over-limit cohort
-- of the break-even ACP figure (offices over the var("decision_period_start") standard with
-- no retrofit, projected scenario). Writes analysis_outputs/berdo_figure_counts.csv.
-- Grain: one row.
{{ config(post_hook="{{ export_csv('berdo_figure_counts.csv', 'office_records') }}") }}

select
    (select count(*) from {{ ref('stg_berdo__buildings') }}) as berdo_records,
    (select count(*) from {{ ref('analysis_office_mixed_use') }}) as mixed_use_offices,
    (select count(*) from {{ ref('analysis_office_ghg_intensity') }}) as office_records,
    (
        select count(*) from {{ ref('analysis_office_ghg_intensity') }}
        where reported_ghg_intensity_kgco2e_sqft >= 0
    ) as reported_intensity_offices,
    (
        select count(*) from {{ ref('berdo_global_cost') }}
        where scenario = 'projected' and energy_price = 'mid' and perspective = 'financial'
            and upgrade_id = 0 and not meets_standard_at_start
    ) as breakeven_cohort
