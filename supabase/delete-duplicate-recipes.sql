-- Where a recipe exists twice and both copies work, keep the better one.
--
-- CHANGES DATA.
--
-- The earlier cleanups only took copies with no ingredients. This is the
-- other kind: two copies of the same recipe that both have ingredients, one
-- of them missing its summary and its times. Creamy Tomato Spaghetti With
-- Preserved Lemon is in the library twice this way.
--
-- Better means, in order: it has a summary, then it has more ingredients,
-- then it has a cooking time, then it is the older of the two. The first
-- three are completeness. The last is only there so the answer is the same
-- every time it runs rather than whichever row Postgres happened to read
-- first.
--
-- Four statements, each standing alone. The Supabase editor commits between
-- them, so nothing here relies on a temporary table surviving.

-- 1. What this is about to do.
with live as (
  select r.*,
    regexp_replace(lower(trim(r.fields->>'title')), '[^a-z0-9]+', ' ', 'g') as key
  from mise_records r
  where r.entity = 'recipe'
    and not exists (
      select 1 from mise_deletions d
      where d.household_id = r.household_id and d.entity = 'recipe' and d.record_id = r.id
    )
),
ranked as (
  select l.id, l.key, l.fields->>'title' as title,
    (l.fields->>'summary' is not null and l.fields->>'summary' <> '') as has_summary,
    coalesce((l.fields->>'prepMinutes')::int, 0) + coalesce((l.fields->>'cookMinutes')::int, 0) as minutes,
    (select count(*) from mise_records i
      where i.household_id = l.household_id and i.entity = 'ingredient'
        and lower(i.fields->>'recipeID') = l.id::text) as ingredients,
    l.fields->>'createdAt' as created,
    count(*) over (partition by l.key) as copies
  from live l
)
select title, id, has_summary, minutes, ingredients,
  row_number() over (
    partition by key
    order by has_summary desc, ingredients desc, (minutes > 0) desc, created
  ) = 1 as keeping
from ranked
where copies > 1
order by title, keeping desc;

-- 2. Tombstone every copy that is not the one being kept.
insert into mise_deletions (household_id, entity, record_id, deleted_at, device_id)
select household_id, 'recipe', id, now(), '00000000-0000-0000-0000-000000000000'::uuid
from (
  select r.household_id, r.id,
    row_number() over (
      partition by regexp_replace(lower(trim(r.fields->>'title')), '[^a-z0-9]+', ' ', 'g')
      order by
        (r.fields->>'summary' is not null and r.fields->>'summary' <> '') desc,
        (select count(*) from mise_records i
          where i.household_id = r.household_id and i.entity = 'ingredient'
            and lower(i.fields->>'recipeID') = r.id::text) desc,
        (coalesce((r.fields->>'prepMinutes')::int, 0) + coalesce((r.fields->>'cookMinutes')::int, 0) > 0) desc,
        r.fields->>'createdAt'
    ) as rank,
    count(*) over (
      partition by regexp_replace(lower(trim(r.fields->>'title')), '[^a-z0-9]+', ' ', 'g')
    ) as copies
  from mise_records r
  where r.entity = 'recipe'
    and not exists (
      select 1 from mise_deletions d
      where d.household_id = r.household_id and d.entity = 'recipe' and d.record_id = r.id
    )
) scored
where copies > 1 and rank > 1
on conflict (household_id, entity, record_id) do nothing;

-- 3. Their ingredients and steps go with them.
insert into mise_deletions (household_id, entity, record_id, deleted_at, device_id)
select c.household_id, c.entity, c.id, now(), '00000000-0000-0000-0000-000000000000'::uuid
from mise_records c
where c.entity in ('ingredient', 'recipeStep')
  and exists (
    select 1 from mise_deletions d
    where d.household_id = c.household_id
      and d.entity = 'recipe'
      and d.record_id::text = lower(c.fields->>'recipeID')
      and d.device_id = '00000000-0000-0000-0000-000000000000'::uuid
  )
on conflict (household_id, entity, record_id) do nothing;

-- 4. Remove the rows, and say what is left.
delete from mise_records r
where r.entity in ('recipe', 'ingredient', 'recipeStep')
  and exists (
    select 1 from mise_deletions t
    where t.household_id = r.household_id
      and t.entity = r.entity
      and t.record_id = r.id
      and t.deleted_at >= r.updated_at
  );

select (select count(*) from mise_records where entity = 'recipe') as recipes_left;
