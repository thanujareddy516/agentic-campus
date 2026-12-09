# UniSphere database (Supabase)

For the full backend guide (API, setup, tests), see [../README.md](../README.md).

## Migrations (run in order)

| File | What it adds |
|---|---|
| `20261204000000_init_schema.sql` | Profiles and roles, departments, courses, classrooms, timetable, enrolments, announcements, leave requests, `review_leave_request()` and the security rules |
| `20261204000100_grant_table_access.sql` | Gives logged-in users access to the tables. New Supabase projects don't do this automatically. |
| `20261204000200_ai_chat_messaging.sql` | Messaging, AI chat history, the AI action log, and leave request checks |
| `20261209000000_chat_documents.sql` | Text of documents uploaded into an AI chat, private to the uploader |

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
| `chat_conversations`, `chat_messages` | AI chat history, private to each user (even the Dean can't read it) | |
| `ai_actions` | Every change the AI proposed, and whether the user confirmed it. Only the Python server writes it. | |

The attendance tables are added separately by the attendance pair.

## Security rules (row-level security)

- **Students** see their own profile, enrolments, leave, messages and chats, and the
  announcements for their courses.
- **Teachers** see the students in their courses, the leave requests for their courses, and the
  messages they send and receive.
- **The Dean (admin)** sees everything except other people's direct messages and AI chats.
- **Anonymous users** see nothing.
- **Only an admin can change someone's role.** The trigger `protect_profile_fields` enforces this.
- **Students can only message their own teachers and the Dean.** The function `can_message()`
  enforces this.
- **Leave requests can't start in the past, can't be longer than 31 days, and can't overlap.**
  The trigger `validate_leave_request` enforces this.
