-- What metadata the imported recipes carry, in one result.
--
-- One statement, because the Supabase editor shows only the last result set
-- and five statements means five runs and four thrown away. Same trap as the
-- one that cost an afternoon with the temporary table.
--
-- The Recipes library screen cannot be designed without this. The 65 seeded
-- recipes are in the repository and countable; the imports rescued from
-- Mealime and NYT Cooking are only here, and whether the library can have
-- real categories at all depends on what they hold.
--
-- Read only. Nothing is written.
with imports as (
  select fields
  from mise_records
  where entity = 'recipe'
    and coalesce(fields->>'sourceType', '') <> 'builtIn'
)
select kind, name, n from (

  -- How much of each field is actually filled in. This decides what a row
  -- can display and which spines are available at all.
  select '1 totals' as kind, 'imported recipes' as name, count(*)::int as n from imports
  union all select '1 totals', 'with at least one tag',
    (count(*) filter (where jsonb_array_length(coalesce(fields->'tags', '[]'::jsonb)) > 0))::int from imports
  union all select '1 totals', 'with at least one dish type',
    (count(*) filter (where jsonb_array_length(coalesce(fields->'dishTypes', '[]'::jsonb)) > 0))::int from imports
  union all select '1 totals', 'with a cooking time',
    (count(*) filter (where coalesce((fields->>'prepMinutes')::int, 0)
                          + coalesce((fields->>'cookMinutes')::int, 0) > 0))::int from imports
  union all select '1 totals', 'with a picture',
    (count(*) filter (where fields->>'imageURL' is not null))::int from imports
  union all select '1 totals', 'with a summary',
    (count(*) filter (where coalesce(fields->>'summary', '') <> ''))::int from imports
  union all select '1 totals', 'hearted',
    (count(*) filter (where (fields->>'isFavorite')::boolean))::int from imports
  union all select '1 totals', 'distinct tags in use',
    (select count(distinct tag)::int
       from imports, lateral jsonb_array_elements_text(coalesce(fields->'tags', '[]'::jsonb)) as tag)

  -- Dish types are computed by DishTypeClassifier from the title and the
  -- ingredients, so they exist even where an importer wrote no tag. If this
  -- section covers the whole library it is the spine the screen is built on.
  union all
  select '2 dish type', dish, count(*)::int
    from imports, lateral jsonb_array_elements_text(coalesce(fields->'dishTypes', '[]'::jsonb)) as dish
   group by dish

  -- The tags the importers wrote. Anything on fewer than five recipes is
  -- noise for this purpose: a section needs enough in it to be worth a tap.
  union all
  select '3 tag', tag, count(*)::int
    from imports, lateral jsonb_array_elements_text(coalesce(fields->'tags', '[]'::jsonb)) as tag
   group by tag
  having count(*) >= 5

) r
order by kind, n desc, name;
