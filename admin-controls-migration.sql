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
