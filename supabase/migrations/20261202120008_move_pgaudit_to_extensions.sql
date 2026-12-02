-- 16 pgaudit landed in public, exposing its event trigger functions through /rest/v1/rpc. Move it to extensions.
alter extension pgaudit set schema extensions;
