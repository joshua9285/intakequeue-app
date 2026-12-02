-- 15 Security hardening from the advisor review.

-- rls_auto_enable is an event trigger function Supabase created for the "auto-enable RLS" setting.
-- The trigger still fires; nobody needs to call it through /rest/v1/rpc.
revoke execute on function public.rls_auto_enable() from public, anon, authenticated;

-- pgaudit: log schema changes and grants/role changes made by the owner role.
-- Row writes are already recorded by the audit_logs triggers.
create extension if not exists pgaudit;
alter role postgres set pgaudit.log to 'ddl, role';
