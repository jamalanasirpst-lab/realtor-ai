-- ============================================================
-- RealtorAI — Supabase Schema (Phase 1 / MVP)
-- ============================================================
-- Run this in the Supabase SQL editor, or via the Supabase CLI:
--   supabase db push
-- ============================================================

-- Extensions
create extension if not exists "uuid-ossp";

-- ------------------------------------------------------------
-- 1. Agencies (brokerages) and Agents
-- ------------------------------------------------------------
create table agencies (
  id uuid primary key default uuid_generate_v4(),
  name text not null,
  province text not null,               -- e.g. 'NS', 'NB', 'NL'
  reco_registration_number text,        -- brokerage registration #, shown on AI-generated marketing per compliance rules
  plan text not null default 'solo',    -- 'solo' | 'team' | 'brokerage'
  stripe_customer_id text,
  stripe_subscription_id text,
  subscription_status text default 'trialing', -- 'trialing' | 'active' | 'past_due' | 'canceled'
  trial_ends_at timestamptz default (now() + interval '14 days'),
  created_by uuid references auth.users(id) default auth.uid(), -- lets the creator read this row back during onboarding, before their agent profile exists
  created_at timestamptz default now()
);

create table agents (
  id uuid primary key references auth.users(id) on delete cascade,
  agency_id uuid references agencies(id) on delete cascade,
  full_name text not null,
  email text not null unique,
  phone text,
  license_number text,                  -- provincial license #, for compliance labeling
  role text not null default 'agent',   -- 'agent' | 'admin'
  created_at timestamptz default now()
);

-- ------------------------------------------------------------
-- 2. Leads (people who came in through the chat widget or manual entry)
-- ------------------------------------------------------------
create table leads (
  id uuid primary key default uuid_generate_v4(),
  agency_id uuid references agencies(id) on delete cascade,
  assigned_agent_id uuid references agents(id),
  full_name text,
  email text,
  phone text,
  source text default 'chat_widget',    -- 'chat_widget' | 'manual' | 'referral'
  intent text,                          -- 'buyer' | 'seller' | 'renter' | 'unknown'
  status text not null default 'new',   -- 'new' | 'contacted' | 'showing' | 'offer' | 'closed' | 'lost'
  budget_min numeric,
  budget_max numeric,
  preferred_areas text[],               -- e.g. ARRAY['Halifax', 'Dartmouth']
  notes text,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- ------------------------------------------------------------
-- 3. Chat widget conversation log
-- ------------------------------------------------------------
create table conversations (
  id uuid primary key default uuid_generate_v4(),
  lead_id uuid references leads(id) on delete cascade,
  agency_id uuid references agencies(id) on delete cascade,
  started_at timestamptz default now()
);

create table messages (
  id uuid primary key default uuid_generate_v4(),
  conversation_id uuid references conversations(id) on delete cascade,
  role text not null,                   -- 'lead' | 'ai' | 'agent'
  content text not null,
  created_at timestamptz default now()
);

-- ------------------------------------------------------------
-- 4. Properties & AI-generated listing copy
-- ------------------------------------------------------------
create table properties (
  id uuid primary key default uuid_generate_v4(),
  agency_id uuid references agencies(id) on delete cascade,
  agent_id uuid references agents(id),
  address text not null,
  city text not null,
  province text not null,
  price numeric,
  bedrooms int,
  bathrooms numeric,
  sqft int,
  property_type text,                   -- 'detached' | 'condo' | 'townhouse' | 'land' etc.
  raw_notes text,                       -- agent's rough input notes
  ai_description text,                  -- AI-generated listing copy (draft — agent must review before publishing)
  ai_description_status text default 'draft', -- 'draft' | 'approved' | 'published'
  created_at timestamptz default now()
);

-- ------------------------------------------------------------
-- 5. CMA (Comparative Market Analysis) drafts
-- ------------------------------------------------------------
create table cma_drafts (
  id uuid primary key default uuid_generate_v4(),
  agency_id uuid references agencies(id) on delete cascade,
  agent_id uuid references agents(id),
  subject_address text not null,
  comparables jsonb,                    -- array of comp properties used
  ai_summary text,                      -- AI-drafted narrative — always labeled "draft, for licensee review"
  created_at timestamptz default now()
);

-- ------------------------------------------------------------
-- 6. Follow-up automation sequences
-- ------------------------------------------------------------
create table followup_sequences (
  id uuid primary key default uuid_generate_v4(),
  agency_id uuid references agencies(id) on delete cascade,
  name text not null,                   -- e.g. 'New buyer lead - 5 touch'
  trigger_status text not null,         -- fires when a lead enters this status
  steps jsonb not null                  -- [{ "delay_days": 0, "channel": "email", "template": "..." }, ...]
);

create table followup_events (
  id uuid primary key default uuid_generate_v4(),
  lead_id uuid references leads(id) on delete cascade,
  sequence_id uuid references followup_sequences(id),
  step_index int not null,
  scheduled_for timestamptz not null,
  sent_at timestamptz,
  status text default 'pending'         -- 'pending' | 'sent' | 'failed' | 'canceled'
);

-- ------------------------------------------------------------
-- 7. Public waitlist (landing page signups — no auth required)
-- ------------------------------------------------------------
create table waitlist (
  id uuid primary key default uuid_generate_v4(),
  email text not null unique,
  source text default 'landing_page',
  created_at timestamptz default now()
);
alter table waitlist enable row level security;
-- Inserts only happen via the waitlist-signup Edge Function using the
-- service role key, so no public insert/select policy is defined here.

-- ------------------------------------------------------------
-- Row Level Security — every table scoped to the agent's agency
-- ------------------------------------------------------------
alter table agencies enable row level security;
alter table agents enable row level security;
alter table leads enable row level security;
alter table conversations enable row level security;
alter table messages enable row level security;
alter table properties enable row level security;
alter table cma_drafts enable row level security;
alter table followup_sequences enable row level security;
alter table followup_events enable row level security;

-- Helper function that bypasses RLS when looking up your own agency_id,
-- avoiding recursive policy-checking-policy loops.
create or replace function get_my_agency_id()
returns uuid
language sql
security definer
stable
as $$
  select agency_id from agents where id = auth.uid()
$$;

-- Agents can only see rows belonging to their own agency
create policy "Agents see own agency" on agents
  for select using (agency_id = get_my_agency_id());

-- Allow any authenticated (signed-in) user to create a NEW agency
-- during onboarding.
create policy "Authenticated users can create an agency" on agencies
  for insert
  with check (auth.uid() is not null);

-- Allow a signed-in user to read the agency they belong to (needed for
-- the agents(*, agencies(*)) join used throughout the app), OR the
-- agency they just created but haven't linked an agent profile to yet
-- (the moment right after signup, during onboarding).
create policy "Agents can read their own agency" on agencies
  for select
  using (
    id = get_my_agency_id() or created_by = auth.uid()
  );

-- Allow a signed-in user to create their OWN agent row during
-- onboarding (id must match their own auth user id).
create policy "Users can create their own agent profile" on agents
  for insert
  to authenticated
  with check (id = auth.uid());

create policy "Agents manage own agency leads" on leads
  for all using (agency_id = get_my_agency_id());

create policy "Agents manage own agency properties" on properties
  for all using (agency_id = get_my_agency_id());

create policy "Agents manage own agency cma drafts" on cma_drafts
  for all using (agency_id = get_my_agency_id());

create policy "Agents manage own agency sequences" on followup_sequences
  for all using (agency_id = get_my_agency_id());

-- Conversations/messages: readable by the owning agency, but the public
-- chat widget writes via a Supabase Edge Function using the service role key,
-- never directly from the browser with the anon key.
create policy "Agents read own agency conversations" on conversations
  for select using (agency_id = get_my_agency_id());

create policy "Agents read own agency messages" on messages
  for select using (
    conversation_id in (
      select id from conversations
      where agency_id = get_my_agency_id()
    )
  );

-- ------------------------------------------------------------
-- Auto-enroll a lead into matching follow-up sequences whenever
-- their status changes (e.g. entering 'new' or 'contacted').
-- The process-followups Edge Function later sends each scheduled step.
-- ------------------------------------------------------------
create or replace function enroll_lead_in_sequences()
returns trigger as $$
declare
  seq record;
  step jsonb;
  step_idx int;
begin
  if (tg_op = 'INSERT') or (new.status is distinct from old.status) then
    for seq in
      select * from followup_sequences
      where agency_id = new.agency_id and trigger_status = new.status
    loop
      step_idx := 0;
      for step in select * from jsonb_array_elements(seq.steps)
      loop
        insert into followup_events (lead_id, sequence_id, step_index, scheduled_for)
        values (
          new.id,
          seq.id,
          step_idx,
          now() + make_interval(days => (step->>'delay_days')::int)
        );
        step_idx := step_idx + 1;
      end loop;
    end loop;
  end if;
  return new;
end;
$$ language plpgsql security definer;

create trigger trg_enroll_lead_in_sequences
  after insert or update of status on leads
  for each row execute function enroll_lead_in_sequences();

-- ------------------------------------------------------------
-- Helpful indexes
-- ------------------------------------------------------------
create index idx_leads_agency on leads(agency_id);
create index idx_leads_status on leads(status);
create index idx_properties_agency on properties(agency_id);
create index idx_messages_conversation on messages(conversation_id);
create index idx_followup_events_scheduled on followup_events(scheduled_for) where status = 'pending';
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
-- Allow agency admins to update their own agency's settings (name, reg #)
drop policy if exists "Admins can update own agency" on agencies;
create policy "Admins can update own agency" on agencies
  for update
  to authenticated
  using (id = get_my_agency_id() and is_agency_admin());

-- Allow agency admins to remove teammates from their own agency
-- (but not themselves, and not people outside their agency).
drop policy if exists "Admins can remove teammates" on agents;
create policy "Admins can remove teammates" on agents
  for delete
  to authenticated
  using (agency_id = get_my_agency_id() and is_agency_admin() and id != auth.uid());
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
-- followup_events had RLS enabled but no policy was ever created,
-- silently blocking all frontend access (reads AND deletes) for
-- anyone using the regular authenticated key. Edge Functions using
-- the service role key were unaffected, which is why sending still
-- worked, but the UI could never actually manage these rows directly.

drop policy if exists "Agents manage own agency followup events" on public.followup_events;
create policy "Agents manage own agency followup events" on public.followup_events
  for all
  to authenticated
  using (
    sequence_id in (
      select id from public.followup_sequences where agency_id = get_my_agency_id()
    )
  );
-- Public contact form submissions from the landing page.
-- No auth required to submit (like waitlist), but only readable
-- via the service role key (Edge Function or Supabase dashboard).

create table if not exists contact_messages (
  id uuid primary key default uuid_generate_v4(),
  name text not null,
  email text not null,
  message text not null,
  created_at timestamptz default now(),
  read boolean not null default false
);

alter table contact_messages enable row level security;
-- No public select/insert policies — all access goes through the
-- contact-message Edge Function using the service role key, same
-- pattern as waitlist-signup.
