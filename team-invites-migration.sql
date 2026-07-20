-- ============================================================
-- Team invites — lets an agency admin invite teammates to join
-- their existing agency instead of each person creating a new one.
-- ============================================================

create table if not exists team_invites (
  id uuid primary key default uuid_generate_v4(),
  agency_id uuid references agencies(id) on delete cascade,
  email text not null,
  role text not null default 'agent',      -- 'agent' | 'admin'
  token uuid not null default uuid_generate_v4(),
  invited_by uuid references agents(id),
  status text not null default 'pending',  -- 'pending' | 'accepted' | 'revoked'
  created_at timestamptz default now(),
  expires_at timestamptz default (now() + interval '7 days')
);

alter table team_invites enable row level security;

-- Helper: is the signed-in user an admin of their agency?
create or replace function is_agency_admin()
returns boolean
language sql
security definer
stable
as $$
  select exists (
    select 1 from agents where id = auth.uid() and role = 'admin'
  )
$$;

-- Admins can create invites for their own agency
drop policy if exists "Admins can create invites" on team_invites;
create policy "Admins can create invites" on team_invites
  for insert
  to authenticated
  with check (agency_id = get_my_agency_id() and is_agency_admin());

-- Admins can see all invites for their own agency
drop policy if exists "Admins can view own agency invites" on team_invites;
create policy "Admins can view own agency invites" on team_invites
  for select
  to authenticated
  using (agency_id = get_my_agency_id());

-- An invited person can see their own invite by matching email, even
-- before they have an agent profile (so they can look it up by token
-- on the join page).
drop policy if exists "Invited user can view own invite" on team_invites;
create policy "Invited user can view own invite" on team_invites
  for select
  to authenticated
  using (lower(email) = lower(auth.email()));

-- Admins can revoke invites; the invited user can mark their own as accepted
drop policy if exists "Admins can update own agency invites" on team_invites;
create policy "Admins can update own agency invites" on team_invites
  for update
  to authenticated
  using (agency_id = get_my_agency_id() or lower(email) = lower(auth.email()));

-- ------------------------------------------------------------
-- Update the agents INSERT policy so a person can join an EXISTING
-- agency if they have a valid pending invite, in addition to the
-- original onboarding case (creating their own new agency).
-- ------------------------------------------------------------
drop policy if exists "Users can create their own agent profile" on agents;
create policy "Users can create their own agent profile" on agents
  for insert
  to authenticated
  with check (
    id = auth.uid()
    and (
      exists (
        select 1 from agencies
        where agencies.id = agents.agency_id
          and agencies.created_by = auth.uid()
      )
      or exists (
        select 1 from team_invites
        where team_invites.agency_id = agents.agency_id
          and lower(team_invites.email) = lower(auth.email())
          and team_invites.status = 'pending'
          and team_invites.expires_at > now()
      )
    )
  );
