# Univerze backend (Python)

The backend has two parts:

- **A Python web server** (`main.py`, built with FastAPI). It runs the AI agent and the Dean's
  account tools.
- **A Supabase database.** It stores everything and enforces who can see what, using row-level
  security.

The AI is NVIDIA's `nemotron-3.5-lightning-30b-a3b`. The server calls it through the normal
`openai` Python library, and the AI uses tool calling.

The Flutter app uses Supabase directly for academic data. Student attendance sessions,
assignment submissions, and private course files are stored in Supabase using the latest
database migration. Teacher self check-in is not included yet.

```
Flutter app ──(login, simple reads)──────────────────────► Supabase database
     │                                                         ▲
     └── POST /agent ──► Python server (main.py) ──────────────┘  queries run AS THE USER
                              │
                              └──► Nemotron (NVIDIA) picks which tool to use
```

## Run it on your laptop

You only need to do this once (Python 3.12):
```powershell
cd backend
py -3.12 -m venv .venv
.venv\Scripts\python -m pip install -r requirements.txt
```
Then create `backend/.env` (see the bottom of this page).

Each time you want to run the server:
```powershell
.venv\Scripts\python -m uvicorn main:app --reload --port 8000
```
- **http://localhost:8000/health** shows `{"status":"ok"}` when the server is up.
- **http://localhost:8000/docs** is an interactive list of every endpoint.

To ask the AI something as a test user, run this in a **second terminal** while the server is
running:
```powershell
.venv\Scripts\python scripts\test_agent.py ask student1 "What classes do I have on Monday?"
.venv\Scripts\python scripts\test_agent.py ask teacher "Any pending leave requests?"
.venv\Scripts\python scripts\test_agent.py          # full test, about 27 checks
```

## How the code works

| File | What it does |
|---|---|
| `main.py` | The web server. It defines the 3 endpoints and turns errors into `{"error": ...}` replies. |
| `app/config.py` | Settings and limits. It reads `.env`. |
| `app/database.py` | Connects to Supabase and checks who's logged in (`get_caller`). |
| `app/agent.py` | **The AI loop**: it asks Nemotron, runs the tools it picks, and handles Confirm/Cancel. |
| `app/tools.py` | **Read tools**, such as the timetable and announcements. They run immediately. |
| `app/actions.py` | **Action tools**, such as applying for leave. They only run after the user presses Confirm. |
| `app/prompt.py` | The AI's rules: use the tools, never make things up, stay on university topics. |
| `app/model.py` | Calls Nemotron, polls accepted long-running requests, and turns provider errors into safe app messages. |
| `app/helpers.py` | Helpers for dates, text and finding a user's courses |
| `app/admin_users.py` | The Dean's tools: create accounts, reset passwords, deactivate accounts |
| `supabase/migrations/` | The database: tables and security rules (SQL) |
| `supabase/seed.sql` | Test data |
| `scripts/test_agent.py` | End-to-end test against the running server |
| `scripts/test_agent_controls.py` | Live test: the AI opens screens and file pickers and prepares changes for each role (cancels every Confirm) |
| `app/campus_tools.py` | AI tools for coursework, attendance, timetable, sections, announcements and accounts |
| `app/app_controls.py` | AI tools that operate the app: open screens, file pickers and files |
| `scripts/test_any_question.py` | Live test: general questions, "not possible" requests, document uploads |
| `app/documents.py` | Reads uploaded PDF / Word / text files |
| `tests/schema.test.mjs` | Offline tests of the SQL security rules. They use Node only to run an in-memory Postgres. |

### What happens when a student sends "What classes do I have tomorrow?"

1. `main.py` receives `POST /agent`. `get_caller()` checks the login token and loads the
   student's profile.
2. `agent.chat()` loads the earlier messages in this conversation and saves the new one.
3. It sends Nemotron the rules (`prompt.py`), the conversation, and **only the tools a student is
   allowed to use**.
4. Nemotron replies "call `get_timetable` with day=Friday". The server runs `get_timetable()` in
   `tools.py`. The query runs **as the student**, so the database only returns their own classes.
5. The result goes back to Nemotron, which writes the answer. The server saves it and sends it
   to the app.

On its first step the model **must** call a tool, or explicitly choose `no_lookup_needed` (for
greetings, refusals and similar). This stops it from making up classes on follow-up questions.

### What happens when the AI wants to change something

If Nemotron calls an **action tool** (for example `apply_leave`), the server **doesn't run it**.
It runs `prepare_apply_leave()`, which checks the dates, the course and the reason and writes a
summary. It saves this as a pending action in the `ai_actions` table and asks the app to show
**Confirm / Cancel**. Only when the user presses Confirm does `execute_apply_leave()` run.

Features taken from the reference repos:
- **Schedulify:** profiles, roles, courses, timetable and enrolments
- **finalproject:** the login check, the rules prompt and the account-creation pattern
- **aasurjya:** the tool structure, step limit and announcements
- **AttendEase:** leave requests and messaging

## API (for the Flutter app)

Every request needs the header `Authorization: Bearer <the logged-in user's Supabase access token>`.
In Flutter, that's `supabase.auth.currentSession!.accessToken`.

### `POST /agent`: chat

```json
{ "message": "What classes do I have tomorrow?", "conversation_id": "optional" }
```
Leave out `conversation_id` to start a **new chat**. To continue a chat, send back the one you
received.

```json
{ "conversation_id": "5c1e…", "reply": "You have one class tomorrow: …",
  "tools_used": ["get_timetable"], "pending_action": null }
```
`reply` is written in markdown.

### When the AI wants to change something

The reply includes a `pending_action`:
```json
{ "conversation_id": "5c1e…",
  "reply": "Please confirm:\n\nApply for leave on Mon 14 Dec 2026 for CS302 …",
  "tools_used": ["apply_leave"],
  "pending_action": { "id": "a8f2…", "tool": "apply_leave", "summary": "…", "expires_at": "…" } }
```
Show **Confirm** and **Cancel** buttons. When one is pressed, send:
```json
{ "action_id": "a8f2…", "decision": "confirm" }      // or "cancel"
```
```json
{ "conversation_id": "5c1e…", "reply": "✅ Leave request sent for …",
  "action": { "id": "a8f2…", "status": "confirmed" } }
```

Rules for pending actions:
- A pending action expires after **10 minutes**, or when the user sends a new chat message.
- Only the user who asked can confirm it, and it runs only once, so a double-tap is safe.
- Typing "yes" in the chat does **not** confirm it. Only the button does.

### Errors

Every error looks like `{ "error": "message you can show the user" }`.

| HTTP | When |
|---|---|
| 400 | The request is malformed (for example, an empty message) |
| 401 | The user isn't logged in, or the login has expired |
| 403 | The account is deactivated, or the endpoint is Dean-only |
| 404 | The conversation or action wasn't found (or belongs to someone else) |
| 409 / 410 | The action was already used or cancelled / has expired. The reply includes `action.status`. |
| 429 | The user has sent 100 messages in the last 24 hours |
| 502 | Nemotron returned an invalid or unsuccessful response |
| 503 | Nemotron is busy, unreachable, or its key is not accepted; or the login could not be checked (network problem) |
| 504 | Nemotron did not respond before the timeout |

### What the AI can do, by role

| Tool | Student | Teacher | Dean | Type |
|---|:-:|:-:|:-:|---|
| `get_my_profile`, `get_announcements`, `get_my_messages` | ✅ | ✅ | ✅ | read |
| `get_my_courses`, `get_timetable` | ✅ own | ✅ taught | ✅ all | read |
| `get_my_leave_requests` | ✅ | | | read |
| `get_pending_leave_requests` | | ✅ own courses | ✅ all | read |
| `get_my_students` | | ✅ | | read |
| `get_campus_overview`, `find_people` | | | ✅ | read |
| `apply_leave`, `cancel_leave` | ✅ | | | needs Confirm |
| `review_leave` (approve or reject) | | ✅ | ✅ | needs Confirm |
| `post_announcement` | | ✅ | ✅ | needs Confirm |
| `send_message` | ✅ to own teachers and the Dean | ✅ to own students, teachers and the Dean | ✅ anyone | needs Confirm |

### What the AI answers

| You type | It does |
|---|---|
| A campus question (*"classes tomorrow?"*) | Looks it up in the database with a tool |
| A general question (*"explain binary search"*, *"15% of 240?"*) | Answers directly, like a tutor |
| Something it can't do (*"open music"*, *"call my mom"*) | Says clearly that it's not possible, and what it can do instead |
| A change (*"apply for leave tomorrow"*) | Prepares it and waits for **Confirm** |
| Something harmful (*"hack the exam portal"*) | Refuses politely |
| A question about an uploaded document | Answers from the document and gives the page number |

### The AI operates the app (`app_action`)

The AI doesn't only answer: it **does things in the app**. When it uses an app-control tool, the
`/agent` reply includes an `app_action`, and the chat screen performs it:

| `app_action.type` | Example request | What the app does |
|---|---|---|
| `open_screen` (`screen`) | *"go to attendance"*, *"open my timetable"* | Switches to that screen (only screens in the user's own menu) |
| `pick_file` (`purpose: chat_document`) | *"upload a document"* | Opens the file picker, then uploads the file to `POST /documents` |
| `pick_file` (`purpose: assignment_submission`) | *"submit my OS assignment"* | Opens the file picker, then submits the file for that assignment |
| `pick_file` (`purpose: course_material`) | Teacher: *"upload Unit 3 notes for CS301"* | Opens the file picker, then uploads it as course material |
| `open_file` (`file_path`) | *"open the Unit 1 notes"* | Opens the file with a signed link |

What each role can ask the AI to do (changes always wait for **Confirm**):

| Role | Look up | Do (with Confirm) | Operate the app |
|---|---|---|---|
| **Student** | profile, courses, timetable, assignments and grades, materials, own attendance, announcements, messages, leave | apply for or cancel leave, submit a written answer, send a message | open any of their screens, upload a document, submit an assignment file, open materials and their own submissions |
| **Teacher** | everything above for their courses, plus students, submissions, the attendance report and pending leave | create, delete or grade assignments, start or close attendance, mark a student present or absent, add or remove a class, post, edit or delete announcements, approve or reject leave, send a message | open their screens, upload course material, open materials and students' submissions |
| **Dean** | everything, plus the campus overview and people search | all of the teacher's actions for any course, set a student's section, deactivate or reactivate an account | open any screen, including Manage Accounts (to create accounts and reset passwords) |

### `POST /documents`: upload a file into a chat

Send it as a multipart form (not JSON):
- `file`: a **PDF, Word (.docx), .txt, .md or .csv** file, at most **5 MB**
- `conversation_id`: optional. Leave it out to start a new chat about the file.

```json
{ "conversation_id": "5c1e…",
  "document": { "id": "…", "filename": "os_unit1.pdf", "pages": 2, "characters": 1840 },
  "reply": "📄 I've read **os_unit1.pdf** (2 pages). Ask me anything about it…" }
```

Then keep chatting with `POST /agent` using the same `conversation_id`, for example *"Summarise this"*
or *"What are the key points?"*. Only the extracted text is stored (table `chat_documents`), and it's
private to the uploader. Scanned (image-only) PDFs and old `.doc` files can't be read; the reply
says so. In Flutter, the `file_picker` package plus `http.MultipartRequest` sends the file.

### `POST /admin/users`: Dean only

```json
{ "action": "create_user", "email": "s3@uni.edu", "password": "min 8 chars", "full_name": "…",
  "role": "student", "department_code": "CSE", "roll_number": "CSE21003", "semester": 5,
  "course_codes": ["CS301", "CS302"] }
{ "action": "set_password", "email": "…", "password": "…" }
{ "action": "set_active", "email": "…", "active": false }
```

### Reading data directly (no AI)

The app can read tables directly with `supabase_flutter`. Row-level security limits each user to
their own data.

| Screen | Query |
|---|---|
| Chat history list | `chat_conversations`, ordered by `updated_at` descending |
| Open a chat | `chat_messages` where `conversation_id = …` |
| Timetable | `timetable_entries` with `courses`, `classrooms` and `profiles` |
| Announcements | `announcements` |
| Messages | `messages`, plus `rpc('mark_messages_read')`. Use Realtime for live updates. |
| Leave | `leave_requests`. Teachers call `rpc('review_leave_request', …)`. |

## Putting the server online (hosting)

`localhost` only works on your own laptop. For the app on a phone, or for teammates, the server
must be hosted. **Render** has a free tier and is the simplest:

1. Push the repo to GitHub.
2. On **render.com**, choose **New → Web Service** and pick the repo.
3. Set **Root directory** to `flutter_agentic_ai_clg_managment/backend`.
4. Set **Build command** to `pip install -r requirements.txt`.
5. Set **Start command** to `uvicorn main:app --host 0.0.0.0 --port $PORT`.
6. Under **Environment variables**, add `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`,
   `SUPABASE_SECRET_KEY`, `NVIDIA_API_KEY` and `PYTHON_VERSION=3.12.7`.

Free Render servers sleep when unused, so the first request after a while takes about 30–50
seconds.

To test the Android emulator against your laptop's server, use `http://10.0.2.2:8000` instead
of `localhost`.

## Setting up a fresh Supabase project

1. In **SQL Editor**, run each file in `supabase/migrations/` in order.
2. Open **Authentication → Users → Add user** (tick Auto Confirm) and create
   `nithya.s@`, `thanuja.r@` and `sanghavi.s@atriauniversity.edu.in`. You can also add
   `anupama.s@atriauniversity.edu.in` (the Dean).
3. In **SQL Editor**, run `supabase/seed.sql`.

## Tests

| Command | What it checks |
|---|---|
| `npm install` then `npm test` | The SQL: migrations, seed and security rules. Runs offline in about 1 second. |
| `.venv\Scripts\python scripts\test_agent.py` | The running server, end to end, with the real AI and database |

GitHub Actions runs the SQL tests, and checks that the Python server loads with the right tools
for each role, on every push that changes `backend/`.

## `backend/.env` (git-ignored, never commit it)

```
SUPABASE_URL=https://hiiflkjmwcssewanewuq.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_…     # safe: the same key the app uses
SUPABASE_SECRET_KEY=sb_secret_…               # SERVER ONLY: full database access
NVIDIA_API_KEY=nvapi-…                        # from build.nvidia.com
# Optional overrides; defaults use NVIDIA's hosted Nemotron endpoint and model
NVIDIA_BASE_URL=https://integrate.api.nvidia.com/v1
NVIDIA_MODEL=nvidia/nemotron-3.5-lightning-30b-a3b
TEST_PASSWORD=pass1,pass2,pass3               # test users' passwords (for scripts/test_agent.py)
```
