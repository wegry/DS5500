with distances as (
    select berdo_id, avg(distance) as mean_distance
    from {{ ref('int_berdo_comstock_matches') }} group by 1
)
select case when b.tax_parcel_id is null then 'missing parcel ID'
            when p.parcel_id is null then 'parcel ID without linked footprint'
            when b.stories_source is null then 'linked footprint without estimate'
            else b.stories_source end as parcel_story_status,
       count(*) as buildings, count_if(b.stories is null) as missing_stories,
       count_if(nullif(trim(b.building_address), '') is null) as missing_address,
       avg(d.mean_distance) as mean_distance
from {{ ref('int_berdo_match_buildings') }} b
left join {{ ref('int_boston_parcel_buildings') }} p on p.parcel_id = b.tax_parcel_id
left join distances d using (berdo_id)
group by 1 order by 1
