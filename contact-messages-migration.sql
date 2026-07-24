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
