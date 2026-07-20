-- ============================================================
-- Fix: missing RLS policies for onboarding
-- ------------------------------------------------------------
-- The original schema enabled RLS on `agencies` and `agents` but
-- never added INSERT policies, so a brand-new signed-in user had
-- no way to create their own agency/agent row. This adds exactly
-- the permissions needed, nothing broader.
-- ============================================================

-- Allow any authenticated (signed-in) user to create a NEW agency.
-- This only allows creating a row — it does not grant read/update
-- access to other agencies.
create policy "Authenticated users can create an agency" on agencies
  for insert
  to authenticated
  with check (true);

-- Allow a signed-in user to read the agency they belong to
-- (needed for the agents(*, agencies(*)) join used on every page).
create policy "Agents can read their own agency" on agencies
  for select
  to authenticated
  using (
    id = (select agency_id from agents where id = auth.uid())
  );

-- Allow a signed-in user to create their OWN agent row (id must
-- match their own auth user id — they cannot create a row for
-- anyone else).
create policy "Users can create their own agent profile" on agents
  for insert
  to authenticated
  with check (id = auth.uid());
