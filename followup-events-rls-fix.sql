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
