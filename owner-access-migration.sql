-- ============================================================
-- Owner (superadmin) access
-- ------------------------------------------------------------
-- Lets YOU (the SaaS founder) see all customer agencies for the
-- owner dashboard, without giving that access to regular agency
-- admins. Uses a dedicated `is_platform_owner` flag on your own
-- agent row rather than hardcoding your email/id into policies.
-- ============================================================

alter table agents add column if not exists is_platform_owner boolean not null default false;

-- Helper: is the signed-in user the platform owner?
create or replace function is_platform_owner()
returns boolean
language sql
security definer
stable
as $$
  select exists (
    select 1 from agents where id = auth.uid() and is_platform_owner = true
  )
$$;

-- Owner can read every agency (for the owner dashboard)
drop policy if exists "Owner can read all agencies" on agencies;
create policy "Owner can read all agencies" on agencies
  for select
  to authenticated
  using (is_platform_owner());

-- Owner can read every agent (to show team sizes, etc.)
drop policy if exists "Owner can read all agents" on agents;
create policy "Owner can read all agents" on agents
  for select
  to authenticated
  using (is_platform_owner());

-- ------------------------------------------------------------
-- IMPORTANT — run this line yourself, once, after the above:
-- Replace YOUR-USER-ID with your own auth user id (find it in
-- Supabase dashboard -> Authentication -> Users -> click your
-- row -> copy the UID shown there).
-- ------------------------------------------------------------
-- update agents set is_platform_owner = true where id = 'YOUR-USER-ID';
