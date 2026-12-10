with outcomes as ({{ matching_eval_outcomes() }}), labeled as (
    select *, held_out_uses_district as district, case when family = 'heat pump' and applicability then 'applicable heat pump'
                   when family = 'heat pump' then 'non-applicable heat pump'
                   else 'non-heat-pump' end as outcome,
           case when gfa_sqft < 10000 then '<10k' when gfa_sqft < 50000 then '10k to <50k'
                else '50k+' end as area_band,
           case when year_built < 1940 then 'pre-1940' when year_built < 1980 then '1940-1979'
                else '1980+' end as vintage
    from outcomes
)
select coalesce(comstock_type, 'all') as office_type, coalesce(heating_fuel, 'all') as heating_fuel,
       district, coalesce(area_band, 'all') as area_band, coalesce(vintage, 'all') as vintage,
       coalesce(outcome, 'all') as outcome, count(distinct held_out_id) as buildings,
       buildings < 10 as small_n, count(*) as predictions, avg(err_pp) as mae_pp,
       avg(signed_pp) as signed_pp
from labeled
group by grouping sets (
    (), (comstock_type), (heating_fuel), (district), (area_band), (vintage), (outcome),
    (comstock_type, heating_fuel), (comstock_type, heating_fuel, outcome),
    (comstock_type, district), (comstock_type, district, outcome),
    (area_band, district), (area_band, district, outcome), (district, outcome)
)
order by 1, 2, 3, 4, 5, 6
