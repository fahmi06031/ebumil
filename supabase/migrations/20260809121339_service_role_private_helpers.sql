-- Edge Functions use the service role for privileged server-side workflows.
-- RLS bypass alone does not imply USAGE on a deliberately private schema.
-- Keep these privileges exclusive to the trusted server role; client roles
-- retain only the narrowly granted helper functions from earlier migrations.
grant usage on schema private to service_role;
grant execute on all functions in schema private to service_role;

alter default privileges in schema private
grant execute on functions to service_role;

comment on schema private is
  'Internal RLS/trigger helpers. Client access is restricted; service_role is used only by trusted Edge Functions.';
