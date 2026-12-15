# Univerze: a campus app with an AI agent

Univerze (earlier called UniSphere) is a university app for **students, teachers and the Dean**.
Its main screen is an **AI assistant that doesn't just answer questions; it does things**. You
can ask it to apply for leave, create a course, add a student, post an announcement or open a
screen, and every change waits for you to press **Confirm**.

| | Link |
|---|---|
| 🌐 Website | https://thanujareddy516.github.io/agentic-campus/ |
| 📱 Android app (latest APK) | https://github.com/thanujareddy516/agentic-campus/releases/latest/download/app-release.apk |
| 🤖 AI server (API docs) | https://unisphere-backend-tgib.onrender.com/docs |

> The AI server is on Render's free plan. If nobody has used it for a while, the first message
> can take up to a minute while it wakes up.

---

## What it does

### For everyone
- **Agentic AI assistant.** The app opens on it. Ask in plain English, for example
  *"What classes do I have tomorrow?"* or *"Take me to attendance"*. It looks things up in the
  database, operates the app (opens screens and file pickers) and answers general study questions.
- **Safe changes.** Anything that changes data shows a **Confirm / Cancel** card first. If your
  role can't do something, the AI says so and tells you who can.
- **Chat with documents.** Upload a PDF, Word or text file and ask questions about it.
- Timetable, announcements, messages, coursework, profile, and a first-time guided tour.

### Students
- See courses, timetable, assignments, grades, materials and their own attendance.
- **Bluetooth attendance check-in** on the phone.
- **Apply for leave** with a calendar. Submit assignments as text or files.

### Teachers
- Start and close attendance (Bluetooth or **manual**), and see attendance reports.
- Create, grade and delete assignments. Upload course materials.
- **Create courses** and **add or remove students** in their own courses.
- Add classes to the timetable, post announcements, and approve or reject leave.

### Dean (admin)
- Everything a teacher can do, for every course.
- **Manage accounts:** create, update, deactivate and reset passwords.
- **Approve sign-ups.** People can sign up themselves, but they can't see anything until the Dean
  approves them.
- Set students' sections and see a campus overview.

---

## How it's built

```
Flutter app (Android / web) ──(login, simple reads)──────────► Supabase (Postgres + Auth + Storage)
        │                                                              ▲
        └── POST /agent ──► Python server (FastAPI) ───────────────────┘ queries run AS THE USER
                                   │
                                   └──► NVIDIA Nemotron picks which tool to use
```

- **App:** Flutter (one codebase for Android and the web).
- **AI server:** Python + FastAPI, hosted on Render. The model is NVIDIA Nemotron with tool
  calling. Each role only gets the tools it's allowed to use.
- **Database:** Supabase. **Row-level security** decides who can see and change what, so even
  the AI can only reach the logged-in user's own data.
- **Hosting and builds (GitHub Actions):** every push to `main` builds a new APK (published as a
  GitHub Release), deploys the website to GitHub Pages and tests the backend. The Android app
  shows a *"New version available"* banner when a newer APK is out.

---

## Project layout

```
agentic-campus/
├── render.yaml                       # Render settings for the AI server
├── .github/workflows/                # build.yml (APK), pages.yml (website), backend.yml (tests)
└── flutter_agentic_ai_clg_managment/
    ├── lib/                          # the Flutter app
    │   ├── main.dart                 # start-up, sign-in check, menu, guided tour
    │   ├── screens/                  # AI chat, coursework, timetable, leave, accounts, profile…
    │   ├── attendance/               # Bluetooth and manual attendance
    │   └── services/                 # talking to Supabase and the AI server, update check
    └── backend/                      # the AI server, see backend/README.md
        ├── main.py                   # web server (endpoints)
        ├── app/                      # the agent, its tools and its rules
        ├── supabase/migrations/      # database tables and security rules (SQL)
        └── tests/                    # database security tests
```

---

## Run it on your laptop

You need [Flutter](https://docs.flutter.dev/get-started/install) and Python 3.12.

**1. AI server** (first terminal). This is optional: without it, the app uses the hosted server.
```powershell
cd flutter_agentic_ai_clg_managment\backend
python -m pip install -r requirements.txt
python -m uvicorn main:app --port 8000
```
It needs a `backend/.env` file with the Supabase and NVIDIA keys. Ask the team for it, and never
commit it. See [backend/README.md](flutter_agentic_ai_clg_managment/backend/README.md#backendenv-git-ignored-never-commit-it).

**2. App** (second terminal):
```powershell
cd flutter_agentic_ai_clg_managment
flutter pub get
flutter run -d chrome                                              # uses the hosted AI server
flutter run -d chrome --dart-define=BACKEND_URL=http://localhost:8000   # uses your laptop's AI server
```

**Common problems on Windows**
- *"Building with plugins requires symlink support"*: turn on **Developer Mode**
  (`start ms-settings:developers`).
- *"Flutter failed to delete a directory … build"*: the project is in a OneDrive folder. Pause
  OneDrive syncing, or delete the `build` folder and run again.

---

## Tests

| Command (in `flutter_agentic_ai_clg_managment/backend`) | What it checks |
|---|---|
| `npm install` then `npm test` | The database security rules (offline, about 2 seconds) |
| `python scripts\test_agent.py` | The running AI server, end to end |
| `flutter analyze` (in `flutter_agentic_ai_clg_managment`) | The app code |

---

## Team

| Who | Part |
|---|---|
| Thanuja | Agentic AI backend: AI server, tools, database and security rules, hosting |
| Sanghavi | App design and screens ,frontend |
| Akshay and Jashan | Bluetooth and manual attendance |

Mentor: Himanshu
