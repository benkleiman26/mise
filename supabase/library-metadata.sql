-- What metadata the imported recipes actually carry.
--
-- The Recipes library screen cannot be designed without this. The 65 seeded
-- recipes are in the repo and can be counted locally; the ~291 rescued from
-- Mealime and NYT Cooking are only here, and whether the library can have
-- real categories at all depends on what they hold. Designing categories for
-- them blind is how the last attempt ended up being two section headers.
--
-- Read only. Nothing is written.
--
-- Run all of it in the Supabase SQL editor and send back every result.

-- 1. How many recipes there are, and how they got here.
select
  coalesce(fields->>'sourceType', 'null') as source_type,
  count(*) as recipes
from mise_records
where entity = 'recipe'
group by 1
order by 2 desc;

-- 2. How much of each field is actually filled in, imports only.
--    builtIn is the 65 that shipped; everything else is the rescued library.
select
  count(*)                                                            as imports,
  count(*) filter (where jsonb_array_length(coalesce(fields->'tags',      '[]'::jsonb)) > 0) as has_any_tag,
  count(*) filter (where jsonb_array_length(coalesce(fields->'dishTypes', '[]'::jsonb)) > 0) as has_any_dish_type,
  count(*) filter (where coalesce((fields->>'prepMinutes')::int, 0)
                       + coalesce((fields->>'cookMinutes')::int, 0) > 0) as has_a_time,
  count(*) filter (where fields->>'imageURL' is not null)              as has_a_picture,
  count(*) filter (where coalesce(fields->>'summary', '') <> '')        as has_a_summary,
  count(*) filter (where (fields->>'isFavorite')::boolean)              as hearted
from mise_records
where entity = 'recipe'
  and coalesce(fields->>'sourceType', '') <> 'builtIn';

-- 3. Every tag on an imported recipe, commonest first. This is the one that
--    decides whether the library gets real categories or computed ones.
select tag, count(*) as recipes
from mise_records,
     lateral jsonb_array_elements_text(coalesce(fields->'tags', '[]'::jsonb)) as tag
where entity = 'recipe'
  and coalesce(fields->>'sourceType', '') <> 'builtIn'
group by 1
having count(*) > 1
order by 2 desc, 1
limit 60;

-- 4. The same for dish types, which are computed from the title and the
--    ingredients, so they exist even where a tag does not.
select dish, count(*) as recipes
from mise_records,
     lateral jsonb_array_elements_text(coalesce(fields->'dishTypes', '[]'::jsonb)) as dish
where entity = 'recipe'
  and coalesce(fields->>'sourceType', '') <> 'builtIn'
group by 1
order by 2 desc, 1;

-- 5. How many tags a recipe carries, as a distribution. One tag each is a
--    different design problem from five tags each.
select tags, count(*) as recipes
from (
  select jsonb_array_length(coalesce(fields->'tags', '[]'::jsonb)) as tags
  from mise_records
  where entity = 'recipe'
    and coalesce(fields->>'sourceType', '') <> 'builtIn'
) t
group by 1
order by 1;
