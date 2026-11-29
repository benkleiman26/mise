-- Remove every recipe with no ingredients, and their orphaned steps.
--
-- CHANGES DATA.
--
-- These came in as a title and a photo and nothing else, from one import pass
-- on 6 November that wrote 55 of them in three seconds. Planning one puts a
-- dinner on the week and nothing on the shopping list.
--
-- Deleting a recipe here loses its source URL too, which is what a re-import
-- would have needed. Anything worth keeping is easier to find again on its
-- own site.
--
-- No temporary tables and no explicit transaction: the Supabase SQL editor
-- commits between statements, so a temp table declared `on commit drop` is
-- gone before the next statement runs. Each statement below stands alone and
-- recomputes what it needs.

-- 1. Tombstones for the recipes. Both phones still hold their own copies, so
--    a row deleted without a tombstone comes straight back on the next push.
insert into mise_deletions (household_id, entity, record_id, deleted_at, device_id)
select r.household_id, 'recipe', r.id, now(), '00000000-0000-0000-0000-000000000000'::uuid
from mise_records r
where r.entity = 'recipe'
  and not exists (
    select 1 from mise_deletions d
    where d.household_id = r.household_id and d.entity = 'recipe' and d.record_id = r.id
  )
  and not exists (
    select 1 from mise_records i
    where i.household_id = r.household_id
      and i.entity = 'ingredient'
      and lower(i.fields->>'recipeID') = r.id::text
  )
on conflict (household_id, entity, record_id) do nothing;

-- 2. Tombstones for their steps, which are about to point at nothing.
insert into mise_deletions (household_id, entity, record_id, deleted_at, device_id)
select s.household_id, 'recipeStep', s.id, now(), '00000000-0000-0000-0000-000000000000'::uuid
from mise_records s
where s.entity = 'recipeStep'
  and exists (
    select 1 from mise_deletions d
    where d.household_id = s.household_id
      and d.entity = 'recipe'
      and d.record_id::text = lower(s.fields->>'recipeID')
      and d.device_id = '00000000-0000-0000-0000-000000000000'::uuid
  )
on conflict (household_id, entity, record_id) do nothing;

-- 3. The rows themselves.
delete from mise_records r
where r.entity in ('recipe', 'recipeStep')
  and exists (
    select 1 from mise_deletions t
    where t.household_id = r.household_id
      and t.entity = r.entity
      and t.record_id = r.id
      and t.deleted_at >= r.updated_at
  );

-- 4. What is left.
select
  (select count(*) from mise_records where entity = 'recipe')     as recipes_left,
  (select count(*) from mise_deletions where entity = 'recipe'
     and device_id = '00000000-0000-0000-0000-000000000000'::uuid) as removed_by_cleanups;
