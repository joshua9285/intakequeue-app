-- The audit log can only grow. Before this, nobody could change it through the app (no write policy), but the table
-- itself did not refuse an UPDATE or DELETE, so a mistake in a future function or a hand-run query could rewrite history.
-- Now the database refuses, whoever asks.
--
-- Limits: a database superuser can still drop this trigger. That is a hosting-account matter (who holds the Supabase
-- owner login), not something a trigger can stop. audit_log_values is not covered here on purpose: the erasure
-- function must be able to blank old and new values when a patient's data is erased (RA 10173). The row in audit_logs,
-- which says who did what and when, stays.

create function private.refuse_audit_log_change() returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception 'The audit log cannot be changed or deleted.' using errcode = 'insufficient_privilege';
end $$;

create trigger audit_logs_append_only_rows before update or delete on public.audit_logs
  for each row execute function private.refuse_audit_log_change();
create trigger audit_logs_append_only_truncate before truncate on public.audit_logs
  for each statement execute function private.refuse_audit_log_change();

-- Belt and braces: the app roles never had a write policy; now they have no write privilege either.
revoke insert, update, delete, truncate on public.audit_logs from anon, authenticated;
revoke insert, update, delete, truncate on public.audit_log_values from anon, authenticated;
