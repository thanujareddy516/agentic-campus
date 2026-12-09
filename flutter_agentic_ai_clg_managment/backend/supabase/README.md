# UniSphere database (Supabase)

For the full backend guide (API, setup, tests), see [../README.md](../README.md).

## Migrations (run in order)

| File | What it adds |
|---|---|
| `20261204000000_init_schema.sql` | Profiles and roles, departments, courses, classrooms, timetable, enrolments, announcements, leave requests, `review_leave_request()` and the security rules |
| `20261204000100_grant_table_access.sql` | Gives logged-in users access to the tables. New Supabase projects don't do this automatically. |
| `20261204000200_ai_chat_messaging.sql` | Messaging, AI chat history, the AI action log, and leave request checks |
| `20261209000000_chat_documents.sql` | Text of documents uploaded into an AI chat, private to the uploader |
| `20261209000100_coursework_attendance.sql` | Assignments, submissions, private course files, saved student attendance, and teacher timetable editing |
| `20261210000100_enrollment_sections.sql` | Per-course student sections for grouped class rosters |

## Comparison with Schedulify

The role and security parts of Schedulify's migrations 005 and 006 are already
adapted in `20261204000000_init_schema.sql`:

- UniSphere uses the three roles its app understands: `student`, `teacher`, and
  `admin` (the Dean).
- Role checks use `SECURITY DEFINER` helpers with a fixed `search_path`, which
  avoids the profile-policy recursion described in Schedulify migration 006.
- `protect_profile_fields()` prevents a signed-in user from changing their own
  role, active status, department, or IDs. Only the Dean or a database admin can
  change those fields.
- Teachers can read enrolled students and review leave only for courses they
  teach. Students see their own enrolments and leave requests.

Schedulify migration 005 also includes attendance tables and its own
`timetables`/published-timetable structure. UniSphere uses `timetable_entries`
and adds its own attendance tables in the latest migration. Copying those
migrations would target different tables and could replace UniSphere's safer
policies. No Schedulify SQL needs to be run on the current Supabase project;
its core role setup is already present there.
## Tables

| Table | Holds | Based on |
|---|---|---|
| `profiles` | Each user's role (`student`, `teacher` or `admin`) and details | Schedulify |
| `departments`, `courses`, `classrooms` | Reference data | Schedulify |
| `timetable_entries` | Which teacher teaches which course, and when | Schedulify |
| `student_enrollments` | Which student takes which course | Schedulify |
| `announcements` | General or course announcements | aasurjya |
| `leave_requests` | Leave requests and their review | AttendEase |
| `messages` | Direct messages | AttendEase |
| `assignments`, `assignment_submissions` | Teacher assignments, student work, and teacher review | UniSphere |
| `course_materials` and private `course-files` bucket | Course notes and documents | UniSphere |
| `attendance_sessions`, `attendance_records` | Teacher-run student attendance and saved reports | UniSphere |
| `chat_conversations`, `chat_messages` | AI chat history, private to each user (even the Dean can't read it) | |
| `ai_actions` | Every change the AI proposed, and whether the user confirmed it. Only the Python server writes it. | |

Teacher self check-in is not included yet. Teachers record student attendance
for a course session; the Dean can view and correct those student records.

## Security rules (row-level security)

- **Students** see their own profile, enrolments, leave, messages and chats, and the
  announcements for their courses.
- **Teachers** see the students in their courses, the leave requests for their courses, and the
  messages they send and receive.
- Teachers can manage timetables for their courses, publish assignments, review
  submissions, and upload course files.
- Students can read assignments and course files for their courses, submit text
  or a file, and view their saved attendance history.
- **The Dean (admin)** sees everything except other people's direct messages and AI chats.
- The Dean can view and correct student attendance, manage timetables,
  assignments, submissions, and course files.
- **Anonymous users** see nothing.
- **Only an admin can change someone's role.** The trigger `protect_profile_fields` enforces this.
- **Students can only message their own teachers and the Dean.** The function `can_message()`
  enforces this.
- **Leave requests can't start in the past, can't be longer than 31 days, and can't overlap.**
  The trigger `validate_leave_request` enforces this.
