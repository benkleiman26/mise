-- Remove every recipe with no ingredients.
--
-- CHANGES DATA. Run find-empty-recipes.sql first if you want to see the list
-- one more time.
--
-- These came in as a title and a photo and nothing else, from one import pass
-- on 6 November that wrote 55 of them in three seconds. 18 sat beside a
-- complete copy and are already gone. The rest are the only copy of that
-- recipe, and they have never worked: planning one puts a dinner on the week
-- and nothing on the shopping list.
--
-- This deletes the recipe, so the title and the photo go with it. The source
-- URL goes too, which is what a re-import would have needed, so anything
-- worth keeping should be found again from its own site rather than from
-- here.
--
-- Tombstones first, then the rows. Both phones still hold their copies, and a
-- row deleted without a tombstone comes back on the next push.
begin;

create temporary table doomed on commit drop as
select r.household_id, r.id, r.fields->>'title' as title
from mise_records r
where r.entity = 'recipe'
  and not exists (
    select 1 from mise_deletions d
    where d.household_id = r.household_id
      and d.entity = 'recipe'
      and d.record_id = r.id
  )
  and not exists (
    select 1 from mise_records i
    where i.household_id = r.household_id
      and i.entity = 'ingredient'
      and lower(i.fields->>'recipeID') = r.id::text
  );

select count(*) as "recipes being removed" from doomed;

insert into mise_deletions (household_id, entity, record_id, deleted_at, device_id)
select household_id, 'recipe', id, now(), '00000000-0000-0000-0000-000000000000'::uuid
from doomed
on conflict (household_id, entity, record_id) do nothing;

-- The steps belonged to them and are now orphans.
insert into mise_deletions (household_id, entity, record_id, deleted_at, device_id)
select s.household_id, 'recipeStep', s.id, now(), '00000000-0000-0000-0000-000000000000'::uuid
from mise_records s
join doomed d on lower(s.fields->>'recipeID') = d.id::text and s.household_id = d.household_id
where s.entity = 'recipeStep'
on conflict (household_id, entity, record_id) do nothing;

delete from mise_records r
where r.entity in ('recipe', 'recipeStep')
  and exists (
    select 1 from mise_deletions t
    where t.household_id = r.household_id
      and t.entity = r.entity
      and t.record_id = r.id
      and t.deleted_at >= r.updated_at
  );

select count(*) as "recipes left" from mise_records where entity = 'recipe';

commit;
