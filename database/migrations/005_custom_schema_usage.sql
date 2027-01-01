-- Schema usage only: API roles can resolve the exposed schema, but no public table or routine privileges are granted.
grant usage on schema uqi to anon, authenticated;
revoke all on all tables in schema uqi from anon, authenticated, public;
revoke all on all routines in schema uqi from anon, authenticated, public;
alter default privileges in schema uqi revoke all on tables from anon, authenticated, public;
alter default privileges in schema uqi revoke all on routines from anon, authenticated, public;
