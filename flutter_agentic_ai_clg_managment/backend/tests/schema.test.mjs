// Database tests: run every migration + the seed in an in-memory Postgres
// (PGlite) with a minimal stand-in for Supabase's auth schema, then check the
// security rules as real users would hit them.
//
// Run: cd backend && npm install && npm test

import { test, before } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { PGlite } from "@electric-sql/pglite";

const root = join(import.meta.dirname, "..", "supabase");
const db = new PGlite();
const ids = {};
// Demo accounts (seed.sql) -> the short names the tests use.
const NAMES = { "nithya.s": "teacher", "thanuja.r": "student1", "sanghavi.s": "student2", "anupama.s": "admin" };
const testName = (email) => NAMES[email.split("@")[0]] ?? email.split("@")[0];
const C1 = "00000000-0000-0000-0000-0000000000c1";
const C2 = "00000000-0000-0000-0000-0000000000c2";

// Run SQL as a user (RLS applies), as anon, or as the server (service_role).
async function as(who, sql, params = []) {
  await db.exec(`reset role; select set_config('request.jwt.claim.sub', '', false);`);
  if (who === "anon" || who === "service_role") await db.exec(`set role ${who}`);
  else {
    await db.query(`select set_config('request.jwt.claim.sub', $1, false)`, [ids[who]]);
    await db.exec(`set role authenticated`);
  }
  try {
    return { rows: (await db.query(sql, params)).rows };
  } catch (e) {
    return { error: e.message, rows: [] };
  } finally {
    await db.exec(`reset role`);
  }
}
const one = async (who, sql, params) => {
  const r = await as(who, sql, params);
  return r.error ? { error: r.error } : Object.values(r.rows[0] ?? {})[0];
};

before(async () => {
  await db.exec(`
    create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    create schema auth; create schema extensions;
    -- Test users stand in for accounts the Dean made (app_metadata.created_by = 'dean').
    -- The sign-up test at the end inserts a public sign-up instead.
    create table auth.users (id uuid primary key default gen_random_uuid(), email text unique,
                             banned_until timestamptz,
                             raw_user_meta_data jsonb default '{}'::jsonb,
                             raw_app_meta_data jsonb default '{"created_by": "dean"}'::jsonb);
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    create publication supabase_realtime;
    grant usage on schema auth to anon, authenticated, service_role;
    grant execute on function auth.uid() to anon, authenticated, service_role;

    -- Minimal stand-in for Supabase Storage (file buckets), used by the coursework migration.
    create schema storage;
    create table storage.buckets (id text primary key, name text not null, public boolean default false,
                                  file_size_limit bigint);
    create table storage.objects (id uuid primary key default gen_random_uuid(),
                                  bucket_id text references storage.buckets(id), name text not null,
                                  owner uuid default auth.uid(), created_at timestamptz default now());
    alter table storage.objects enable row level security;
    grant usage on schema storage to anon, authenticated, service_role;
    grant select, insert, delete on storage.objects to authenticated;
  `);
  const migrations = readdirSync(join(root, "migrations")).filter((f) => f.endsWith(".sql")).sort();
  for (const f of migrations) await db.exec(readFileSync(join(root, "migrations", f), "utf8"));

  await db.exec(`insert into auth.users (email) values
    ('nithya.s@atriauniversity.edu.in'), ('thanuja.r@atriauniversity.edu.in'), ('sanghavi.s@atriauniversity.edu.in'),
    ('anupama.s@atriauniversity.edu.in'), ('outsider@atriauniversity.edu.in');`);
  const seed = readFileSync(join(root, "seed.sql"), "utf8");
  await db.exec(seed);
  await db.exec(seed); // seed must be safe to re-run
  for (const r of (await db.query(`select email, id from auth.users`)).rows) ids[testName(r.email)] = r.id;
});

// ---------------------------------------------------------------- profiles
test("signup creates profiles; seed sets roles", async () => {
  const r = await db.query(`select email, role from public.profiles order by email`);
  const roles = Object.fromEntries(r.rows.map((x) => [testName(x.email), x.role]));
  assert.deepEqual(roles, { admin: "admin", outsider: "student", student1: "student", student2: "student", teacher: "teacher" });
});

test("students cannot make themselves admin, but can edit their name", async () => {
  assert.ok((await as("student1", `update profiles set role = 'admin' where id = auth.uid()`)).error);
  assert.ok(!(await as("student1", `update profiles set full_name = 'Thanuja R.' where id = auth.uid()`)).error);
});

test("profile visibility: own, teachers, all active students for teachers; admin sees all", async () => {
  assert.equal((await as("student1", `select 1 from profiles where id = $1`, [ids.student2])).rows.length, 0);
  assert.equal((await as("student1", `select 1 from profiles where id = $1`, [ids.teacher])).rows.length, 1);
  // Teachers see every active student (so they can add them to their courses).
  assert.equal(await one("teacher", `select count(*)::int from profiles where role = 'student'`), 3);
  assert.equal(await one("admin", `select count(*)::int from profiles`), 5);
});

test("anonymous users see nothing", async () => {
  for (const t of ["profiles", "courses", "announcements", "messages", "chat_messages", "ai_actions"]) {
    const r = await as("anon", `select count(*)::int n from ${t}`);
    assert.ok(r.error || r.rows[0].n === 0, `anon can read ${t}`);
  }
});

// ---------------------------------------------------------- announcements
test("announcements: teachers post, students read their own", async () => {
  assert.ok((await as("student1", `insert into announcements (title, body) values ('x', 'y')`)).error);
  assert.ok(!(await as("teacher", `insert into announcements (course_id, title, body) values ($1, 'Quiz', 'Bring calculators')`, [C1])).error);
  assert.equal(await one("student1", `select count(*)::int from announcements`), 3);
  assert.equal(await one("outsider", `select count(*)::int from announcements`), 1); // only the general one
});

// ---------------------------------------------------------------- leave
test("leave: apply, validation, privacy, review", async () => {
  const r = await as("student1", `insert into leave_requests (course_id, from_date, to_date, reason)
    values ($1, current_date + 3, current_date + 4, 'Sick') returning id`, [C1]);
  assert.ok(!r.error, r.error);
  const leave = r.rows[0].id;

  assert.match((await as("student1", `insert into leave_requests (from_date, to_date, reason)
    values (current_date - 2, current_date - 1, 'Late')`)).error, /past/);
  assert.match((await as("student1", `insert into leave_requests (from_date, to_date, reason)
    values (current_date + 1, current_date + 60, 'Long trip')`)).error, /31 days/);
  assert.match((await as("student1", `insert into leave_requests (course_id, from_date, to_date, reason)
    values ($1, current_date + 4, current_date + 5, 'Again')`, [C1])).error, /already have/);
  assert.match((await as("outsider", `insert into leave_requests (course_id, from_date, to_date, reason)
    values ($1, current_date + 1, current_date + 1, 'Sick')`, [C1])).error, /not enrolled/);
  assert.ok((await as("student1", `insert into leave_requests (from_date, to_date, reason, status)
    values (current_date + 10, current_date + 10, 'x y z', 'approved')`)).error, "self-approved leave");
  assert.ok((await as("teacher", `insert into leave_requests (from_date, to_date, reason)
    values (current_date + 1, current_date + 1, 'Teacher')`)).error, "teachers cannot apply");

  assert.equal((await as("student2", `select 1 from leave_requests where id = $1`, [leave])).rows.length, 0);
  assert.equal((await one("student1", `select review_leave_request($1, 'approved')`, [leave])).error, "not_allowed");
  assert.equal((await one("teacher", `select review_leave_request($1, 'maybe')`, [leave])).error, "invalid_decision");
  assert.equal((await one("teacher", `select review_leave_request($1, 'approved', 'Get well')`, [leave])).success, true);
  assert.equal((await one("teacher", `select review_leave_request($1, 'rejected')`, [leave])).error, "already_reviewed");
  assert.equal(await one("student1", `select status from leave_requests where id = $1`, [leave]), "approved");
});

test("leave: students can cancel only their own pending requests", async () => {
  const r = await as("student1", `insert into leave_requests (from_date, to_date, reason)
    values (current_date + 20, current_date + 20, 'Event') returning id`);
  const leave = r.rows[0].id;
  await as("student2", `delete from leave_requests where id = $1`, [leave]);
  assert.equal(await one("admin", `select count(*)::int from leave_requests where id = $1`, [leave]), 1);
  await as("student1", `delete from leave_requests where id = $1`, [leave]);
  assert.equal(await one("admin", `select count(*)::int from leave_requests where id = $1`, [leave]), 0);
});

// ---------------------------------------------------------------- messages
test("messages: who can message whom", async () => {
  const send = (from, to, body = "Hello") =>
    as(from, `insert into messages (recipient_id, body) values ($1, $2)`, [ids[to], body]);
  assert.ok(!(await send("student1", "teacher")).error, "student -> own teacher");
  assert.ok(!(await send("student1", "admin")).error, "student -> Dean");
  assert.ok((await send("student1", "student2")).error, "student -> student blocked");
  assert.ok((await send("outsider", "teacher")).error, "student -> someone else's teacher blocked");
  assert.ok(!(await send("teacher", "student2")).error, "teacher -> own student");
  assert.ok((await send("teacher", "outsider")).error, "teacher -> unrelated student blocked");
  assert.ok(!(await send("admin", "outsider")).error, "Dean -> anyone");
  assert.ok((await send("teacher", "student1", "   ")).error, "empty message blocked");
  assert.ok((await as("student1", `insert into messages (sender_id, recipient_id, body) values ($1, $2, 'fake')`,
    [ids.teacher, ids.student2])).error, "cannot send as someone else");
});

test("messages: privacy and read receipts", async () => {
  assert.equal(await one("student2", `select count(*)::int from messages where sender_id = $1`, [ids.student1]), 0);
  assert.ok((await as("student2", `update messages set read_at = now()`)).error, "direct update must be blocked");
  const teacherUnread = await one("teacher", `select count(*)::int from messages where recipient_id = auth.uid() and read_at is null`);
  assert.ok(teacherUnread >= 1);

  // student2 tries to mark ALL message ids read, including the teacher's: only their own change
  const all = (await db.query(`select array_agg(id) a from messages`)).rows[0].a;
  const unread = await one("student2", `select count(*)::int from messages where recipient_id = auth.uid() and read_at is null`);
  assert.ok(unread >= 1);
  assert.equal(await one("student2", `select mark_messages_read($1)`, [all]), unread);
  assert.equal(await one("student2", `select count(*)::int from messages where recipient_id = auth.uid() and read_at is null`), 0);
  assert.equal(await one("teacher", `select count(*)::int from messages where recipient_id = auth.uid() and read_at is null`), teacherUnread);
});

// ---------------------------------------------------------------- chat + ai_actions
test("chat history is private to each user", async () => {
  const c = await as("student1", `insert into chat_conversations (title) values ('Test') returning id`);
  const conv = c.rows[0].id;
  assert.ok(!(await as("student1", `insert into chat_messages (conversation_id, role, content) values ($1, 'user', 'hi')`, [conv])).error);
  assert.ok((await as("student2", `insert into chat_messages (conversation_id, role, content) values ($1, 'user', 'x')`, [conv])).error);
  assert.equal(await one("student2", `select count(*)::int from chat_conversations`), 0);
  assert.equal(await one("student2", `select count(*)::int from chat_messages`), 0);
  assert.equal(await one("admin", `select count(*)::int from chat_messages`), 0); // even the Dean can't read chats
});

test("ai_actions: only the server writes; users read their own", async () => {
  assert.ok((await as("student1", `insert into ai_actions (user_id, tool, summary) values (auth.uid(), 'apply_leave', 'x')`)).error);
  const r = await as("service_role", `insert into ai_actions (user_id, tool, summary) values ($1, 'apply_leave', 'x') returning id`, [ids.student1]);
  assert.ok(!r.error, r.error);
  assert.ok((await as("student1", `update ai_actions set status = 'confirmed'`)).error);
  assert.equal(await one("student1", `select count(*)::int from ai_actions`), 1);
  assert.equal(await one("student2", `select count(*)::int from ai_actions`), 0);
  assert.equal(await one("admin", `select count(*)::int from ai_actions`), 1);
});

// ---------------------------------------------------------------- uploaded documents
test("uploaded documents are private to the uploader", async () => {
  const c = await as("student1", `insert into chat_conversations (title) values ('Notes') returning id`);
  const conv = c.rows[0].id;
  const doc = `insert into chat_documents (conversation_id, filename, char_count, text_content) values ($1, 'notes.pdf', 5, 'hello')`;
  assert.ok(!(await as("student1", doc, [conv])).error, "owner can attach a document");
  assert.ok((await as("student2", doc, [conv])).error, "nobody can attach to someone else's chat");
  assert.equal(await one("student2", `select count(*)::int from chat_documents`), 0);
  assert.equal(await one("teacher", `select count(*)::int from chat_documents`), 0);
  assert.equal(await one("admin", `select count(*)::int from chat_documents`), 0); // not even the Dean
  const anon = await as("anon", `select count(*)::int n from chat_documents`);
  assert.ok(anon.error || anon.rows[0].n === 0, "anonymous users see nothing");
  await as("student1", `delete from chat_conversations where id = $1`, [conv]);
  assert.equal(await one("service_role", `select count(*)::int from chat_documents where conversation_id = $1`, [conv]), 0,
    "deleting the chat deletes its documents");
});

// ---------------------------------------------------------------- automatic enrolment
test("new students are enrolled automatically; teachers are not", async () => {
  // A brand-new sign-up after the courses exist.
  const r = await db.query(`insert into auth.users (email) values ('newstudent@atriauniversity.edu.in') returning id`);
  const id = r.rows[0].id;
  const codes = async () => (await db.query(
    `select coalesce(string_agg(c.code, ',' order by c.code), '') s from student_enrollments e
     join courses c on c.id = e.course_id where e.student_id = $1`, [id])).rows[0].s;
  assert.equal(await codes(), "CS301,CS302", "new student gets every course that has classes");

  // The outsider (created before any courses existed) is untouched by later changes elsewhere.
  assert.equal((await db.query(`select count(*)::int n from student_enrollments where student_id = $1`, [ids.outsider])).rows[0].n, 0);

  // Made a teacher by the Dean -> student enrolments removed.
  await db.query(`update profiles set role = 'teacher' where id = $1`, [id]);
  assert.equal(await codes(), "", "a teacher has no student enrolments");

  // Back to student -> enrolled again.
  await db.query(`update profiles set role = 'student' where id = $1`, [id]);
  assert.equal(await codes(), "CS301,CS302");
});

test("automatic enrolment follows the department; courses the Dean chose are kept", async () => {
  // A second department with one scheduled course.
  await db.exec(`
    insert into departments (id, name, code) values ('00000000-0000-0000-0000-0000000000e1', 'Mathematics', 'MATX');
    insert into courses (id, code, name, department_id) values
      ('00000000-0000-0000-0000-0000000000e2', 'MX101', 'Calculus', '00000000-0000-0000-0000-0000000000e1');
    insert into timetable_entries (course_id, faculty_id, day_of_week, start_time, end_time)
      select '00000000-0000-0000-0000-0000000000e2', id, 6, '09:00', '10:00' from profiles where email = 'nithya.s@atriauniversity.edu.in';`);
  const codes = async (id) => (await db.query(
    `select coalesce(string_agg(c.code || case when e.auto_enrolled then '' else '*' end, ',' order by c.code), '') s
     from student_enrollments e join courses c on c.id = e.course_id where e.student_id = $1`, [id])).rows[0].s;

  // Step 1 (as the Dean's account creation does): the login is created -> profile without a department.
  const id = (await db.query(`insert into auth.users (email) values ('deanmade@atriauniversity.edu.in') returning id`)).rows[0].id;
  assert.equal(await codes(id), "CS301,CS302,MX101", "no department yet: every scheduled course");

  // Step 2: the Dean set a course on purpose (upsert with auto_enrolled = false).
  await db.query(`insert into student_enrollments (student_id, course_id, auto_enrolled)
                  values ($1, '00000000-0000-0000-0000-0000000000c1', false)
                  on conflict (student_id, course_id) do update set auto_enrolled = false`, [id]);

  // Step 3: department set to Mathematics -> automatic CS courses go, the Dean's CS301 stays.
  await db.query(`update profiles set department_id = '00000000-0000-0000-0000-0000000000e1' where id = $1`, [id]);
  assert.equal(await codes(id), "CS301*,MX101", "only the department's courses + the Dean's choice");

  // Re-saving the same department changes nothing.
  await db.query(`update profiles set department_id = '00000000-0000-0000-0000-0000000000e1' where id = $1`, [id]);
  assert.equal(await codes(id), "CS301*,MX101");

  // Existing students' chosen courses (from the seed) are never touched by this rule.
  assert.equal(await codes(ids.student1), "CS301*,CS302*");
});

// ---------------------------------------------------------------- public sign-up
test("public sign-ups wait for the Dean's approval", async () => {
  // A stranger signs up with the public key (no created_by = 'dean').
  const id = (await db.query(
    `insert into auth.users (email, raw_user_meta_data, raw_app_meta_data)
     values ('signup@atriauniversity.edu.in', '{"full_name": "New Person"}', '{"provider": "email"}') returning id`)).rows[0].id;
  ids.signup = id;
  const p = (await db.query(`select role, is_active, approval_status, full_name from profiles where id = $1`, [id])).rows[0];
  assert.deepEqual(p, { role: "student", is_active: false, approval_status: "pending", full_name: "New Person" },
    "starts as a pending student");
  const enrolled = async () =>
    (await db.query(`select count(*)::int n from student_enrollments where student_id = $1`, [id])).rows[0].n;
  assert.equal(await enrolled(), 0, "not enrolled before approval");

  // Before approval: sees only their own profile, no campus data.
  assert.equal(await one("signup", `select count(*)::int from profiles`), 1, "only their own profile");
  for (const t of ["courses", "timetable_entries", "departments", "classrooms", "announcements"])
    assert.equal(await one("signup", `select count(*)::int from ${t}`), 0, `no ${t} before approval`);

  // Cannot approve themselves or change their role.
  assert.ok((await as("signup", `update profiles set is_active = true where id = $1`, [id])).error, "cannot self-approve");
  assert.ok((await as("signup", `update profiles set approval_status = 'approved' where id = $1`, [id])).error,
    "cannot change own review status");
  assert.ok((await as("signup", `update profiles set role = 'admin' where id = $1`, [id])).error, "cannot self-promote");

  // The Dean (server) approves -> active, enrolled, and can see campus data.
  await as("service_role", `update profiles set is_active = true where id = $1`, [id]);
  assert.ok((await enrolled()) > 0, "enrolled automatically once approved");
  assert.ok((await one("signup", `select count(*)::int from courses`)) > 0, "sees courses once approved");
  assert.ok((await one("signup", `select count(*)::int from profiles where role = 'teacher'`)) > 0,
    "sees teachers once approved");
});

test("an admin-dropped course stays dropped after automatic enrolment runs", async () => {
  const id = (await db.query(
    `insert into auth.users (email) values ('manualcourses@atriauniversity.edu.in') returning id`)).rows[0].id;
  await db.query(
    `update student_enrollments set status = 'dropped', auto_enrolled = false
     where student_id = $1 and course_id = $2`, [id, C2]);
  await db.query(`update profiles set department_id = department_id where id = $1`, [id]);
  const rows = (await db.query(
    `select course_id, status from student_enrollments
     where student_id = $1 and course_id in ($2, $3) order by course_id`, [id, C1, C2])).rows;
  assert.deepEqual(rows, [
    { course_id: C1, status: "active" },
    { course_id: C2, status: "dropped" },
  ]);
});

test("course attendance counts only the caller's completed sessions", async () => {
  await db.query(`
    with sessions as (
      insert into attendance_sessions(course_id, teacher_id, closed_at)
      values ($1, $2, now()), ($1, $2, null), ($3, $2, now())
      returning id, course_id
    )
    insert into attendance_records(session_id, student_id, status)
    select id, $4::uuid, case when course_id = $1 then 'present' else 'absent' end from sessions
    union all select id, $5::uuid, 'absent' from sessions
  `, [C1, ids.teacher, C2, ids.student1, ids.student2]);
  const result = await as("student1", "select course_id, attended::int, total::int from my_course_attendance() order by course_id");
  assert.deepEqual(result.rows, [
    { course_id: C1, attended: 1, total: 1 },
    { course_id: C2, attended: 0, total: 1 },
  ]);
  assert.ok((await as("anon", "select * from my_course_attendance()")).error);
});

test("deadlines reject late answers and edits but permit grading", async () => {
  const assignment = (await db.query(
    `insert into assignments(course_id, created_by, title, due_at)
     values ($1, $2, 'Deadline test', now() + interval '1 day') returning id`,
    [C1, ids.teacher])).rows[0].id;
  const submit = `insert into assignment_submissions(assignment_id, response, submitted_at)
    values ($1, 'Answer', '2000-01-01') returning submitted_at > '2000-01-01' as stamped`;
  assert.equal(await one("student1", submit, [assignment]), true);
  await db.query("update assignments set due_at = now() where id = $1", [assignment]);
  assert.match((await as("student2", submit, [assignment])).error, /deadline has passed/);
  const edit = "update assignment_submissions set response = 'Late edit' where assignment_id = $1";
  assert.match((await as("student1", edit, [assignment])).error, /deadline has passed/);
  const grade = "update assignment_submissions set grade = 80 where assignment_id = $1 returning grade::int";
  assert.equal(await one("teacher", grade, [assignment]), 80);
});
test("teachers can create courses and then teach them; students cannot", async () => {
  const add = (who, code) => as(who, `insert into courses (code, name, credits) values ($1, 'New Course', 3) returning id`, [code]);
  assert.ok((await add("student1", "ST100")).error, "students cannot create courses");

  const r = await add("teacher", "TC100");
  assert.ok(!r.error, r.error);
  const id = r.rows[0].id;
  assert.equal((await db.query(`select created_by from courses where id = $1`, [id])).rows[0].created_by, ids.teacher,
    "recorded as the teacher's course");

  // Cannot pretend another person created it.
  assert.ok((await as("teacher", `insert into courses (code, name, created_by) values ('TC101', 'X', $1)`, [ids.admin])).error,
    "cannot create a course in someone else's name");

  // The creator counts as its teacher: can add its first class and an assignment.
  assert.ok(!(await as("teacher", `insert into timetable_entries (course_id, faculty_id, day_of_week, start_time, end_time)
    values ($1, $2, 3, '15:00', '16:00')`, [id, ids.teacher])).error, "can add the first class");
  assert.ok(!(await as("teacher", `insert into assignments (course_id, title, due_at) values ($1, 'HW1', now() + interval '7 days')`,
    [id])).error, "can post an assignment");

  // Teachers cannot rename courses or delete courses assigned by someone else.
  assert.equal((await as("teacher", `update courses set name = 'Renamed' where id = $1 returning id`, [id])).rows.length, 0);
  assert.equal((await as("teacher", `delete from courses where id = $1 returning id`, [C1])).rows.length, 0);
  assert.ok(!(await as("teacher", `insert into student_enrollments (student_id, course_id) values ($1, $2)`, [ids.student1, id])).error,
    "teachers can enrol students in a course they created");

  // The Dean can still create courses.
  assert.ok(!(await add("admin", "AD100")).error, "the Dean can create courses");
});

test("teachers can remove and add students only in courses they teach", async () => {
  const count = async (course) => (await db.query(
    `select count(*)::int n from student_enrollments where student_id = $1 and course_id = $2`, [ids.student1, course])).rows[0].n;
  // A course the teacher has nothing to do with.
  const other = (await db.query(`insert into courses (code, name) values ('OT100', 'Other') returning id`)).rows[0].id;
  await db.query(`insert into student_enrollments (student_id, course_id) values ($1, $2), ($1, $3) on conflict do nothing`,
    [ids.student1, C1, other]);

  await as("teacher", `delete from student_enrollments where student_id = $1 and course_id = $2`, [ids.student1, other]);
  assert.equal(await count(other), 1, "cannot remove from another teacher's course");
  await as("student1", `delete from student_enrollments where student_id = $1 and course_id = $2`, [ids.student1, C1]);
  assert.equal(await count(C1), 1, "students cannot remove themselves");
  await as("teacher", `delete from student_enrollments where student_id = $1 and course_id = $2`, [ids.student1, C1]);
  assert.equal(await count(C1), 0, "the course's teacher can remove a student");
  // Adding back: only into their own courses, and students cannot add themselves.
  assert.ok((await as("student1", `insert into student_enrollments (student_id, course_id) values ($1, $2)`, [ids.student1, C1])).error,
    "students cannot enrol themselves");
  assert.ok(!(await as("teacher", `insert into student_enrollments (student_id, course_id) values ($1, $2)`, [ids.student1, C1])).error,
    "the course's teacher can enrol a student");
  await db.query(`delete from student_enrollments where student_id = $1 and course_id = $2`, [ids.student1, other]);
  assert.ok((await as("teacher", `insert into student_enrollments (student_id, course_id) values ($1, $2)`, [ids.student1, other])).error,
    "cannot enrol into another teacher's course");
  // Teachers can find any active student to add (e.g. student2).
  assert.equal(await one("teacher", `select count(*)::int from profiles where id = $1`, [ids.student2]), 1);
  // Students still cannot see each other.
  assert.equal(await one("student1", `select count(*)::int from profiles where id = $1`, [ids.student2]), 0);
});

test("only the creator teacher or Dean can delete a course", async () => {
  const add = "insert into courses (code, name) values ($1, 'Disposable course') returning code";
  assert.equal(await one("teacher", add, ["DEL1"]), "DEL1");
  assert.equal(await one("admin", add, ["DEL2"]), "DEL2");
  const remove = "delete from courses where code = $1 returning code";
  assert.equal((await as("student1", remove, ["DEL1"])).rows.length, 0);
  assert.equal((await as("teacher", remove, ["DEL2"])).rows.length, 0);
  assert.equal(await one("teacher", remove, ["DEL1"]), "DEL1");
  assert.equal(await one("admin", remove, ["DEL2"]), "DEL2");
});

test("only Atria University emails can have an account", async () => {
  const add = (email) => db.query(`insert into auth.users (email) values ($1)`, [email]);
  await assert.rejects(add("stranger@gmail.com"), /Atria University emails/, "gmail sign-up is refused");
  await assert.rejects(add("fake@atriauniversity.edu.in.evil.com"), /Atria University emails/, "look-alike domain refused");
  await add("NewPerson@AtriaUniversity.edu.in"); // any capitalisation of the real domain works
  await assert.rejects(db.query(`update auth.users set email = 'moved@gmail.com' where id = $1`, [ids.student1]),
    /Atria University emails/, "cannot change an email to a non-Atria one");
});
