-- =====================================================================
-- UniSphere: let the backend server reach every table.
--
-- The backend's server key (service_role) was granted access to the tables
-- that existed at the time. Tables added later (assignments, submissions,
-- course materials, attendance, chat documents) didn't get it, so server-side
-- reads such as a student's own attendance failed with "permission denied".
--
-- service_role is only used by the Python backend, never by the app.
-- Run once: SQL Editor -> paste -> Run.
-- =====================================================================

grant usage on schema public to service_role;
grant select, insert, update, delete on all tables in schema public to service_role;

-- Tables created from now on get the same access automatically.
alter default privileges in schema public
  grant select, insert, update, delete on tables to service_role;
