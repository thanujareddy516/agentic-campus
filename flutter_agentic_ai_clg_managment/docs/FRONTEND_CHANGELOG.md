# UniSphere Flutter frontend changelog

This document describes the frontend integration with the existing UniSphere backend. The
`backend/` directory was inspected and left unchanged.

## Files created

| File | Reason and important code | Backend feature connected |
|---|---|---|
| `lib/screens/sign_in_screen.dart` | Email/password form using Supabase Auth. Supabase owns credential checking and session creation; the app displays authentication errors. | Supabase Auth password sign-in (`/auth/v1/token?grant_type=password` through `supabase_flutter`). The resulting session token authenticates the FastAPI calls. |
| `lib/screens/feature_screen.dart` | AI chat, chat history, Confirm/Cancel buttons, data lists, account-management form, and explicit empty/error/pending states. | `POST /agent`; direct RLS-protected tables `chat_conversations`, `chat_messages`, `ai_actions`, `timetable_entries`, `student_enrollments`, `announcements`, `leave_requests`, `messages`, `profiles`; RPC `mark_messages_read`; `POST /admin/users`. |
| `lib/services/unisphere_service.dart` | Beginner-readable collection of Supabase reads/RPC calls and authenticated JSON POST requests. It sends the current access token and turns backend errors into visible exceptions. | Existing API routes `POST /agent` and `POST /admin/users`; existing Supabase tables/RPC from migrations. No new API paths are introduced. |
| `test/widget_test.dart` | Updated the old prototype-only widget test so it checks the setup/configuration screen without needing a live Supabase account. | Verifies configuration guidance only; no backend call. |
| `docs/FRONTEND_CHANGELOG.md` | This implementation record, endpoint map, unsupported-feature list, and run instructions. | Documents all connected backend surfaces. |

## Files modified

| File | What changed and why | Backend feature connected |
|---|---|---|
| `lib/main.dart` | Replaced the simulated role dropdown and placeholder navigation with Supabase initialization, session/profile loading, sign-in/sign-out, role-based sidebar choices, and the existing UniSphere navy/blue drawer/home visual style. Configuration is read through `--dart-define`; no server key is embedded. Attendance, assignments, and settings open an explicit unsupported screen. | Supabase Auth/session and `profiles`; role controls whether the Dean-only account screen is shown. Feature calls are handled by the service below. |
| `pubspec.yaml` | Added `supabase_flutter` for Supabase Auth/database/RPC access and `http` for FastAPI requests. | Enables the already-existing Supabase and FastAPI interfaces. |
| `pubspec.lock` | Updated by Flutter dependency resolution to pin the packages required by `pubspec.yaml`. | Same as above. |
| `android/app/src/main/AndroidManifest.xml` | Added Android Internet permission. Enabled cleartext HTTP to support the backend's documented local `http://` development URL; deployed backend URLs should use HTTPS. | Network transport required for Supabase and the FastAPI API. |
| `linux/flutter/generated_plugin_registrant.cc` | Regenerated to register the transitive App Links and URL launcher plugins. | Generated Flutter platform wiring required by the newly resolved package graph. |
| `linux/flutter/generated_plugins.cmake` | Regenerated Linux plugin and FFI plugin list. | Generated Flutter platform wiring required by the newly resolved package graph. |
| `macos/Flutter/GeneratedPluginRegistrant.swift` | Regenerated to register App Links, shared preferences, and URL launcher plugins. | Generated Flutter platform wiring required by the newly resolved package graph. |
| `windows/flutter/generated_plugin_registrant.cc` | Regenerated to register App Links and URL launcher plugins. | Generated Flutter platform wiring required by the newly resolved package graph. |
| `windows/flutter/generated_plugins.cmake` | Regenerated Windows plugin and FFI plugin list. | Generated Flutter platform wiring required by the newly resolved package graph. |

## Endpoint and feature details

### HTTP API

- **`POST /agent` — chat:** request body is `{"message":"...","conversation_id":"optional UUID"}`. The reply provides a `conversation_id`, markdown `reply`, `tools_used`, and nullable `pending_action`. The app re-reads the persisted conversation after sending.
- **`POST /agent` — confirm/cancel:** request body is `{"action_id":"UUID","decision":"confirm"}` or `"cancel"`. Pending actions are shown with explicit buttons. The app surfaces the backend's error message for expired, already-used, forbidden, rate-limited, or unavailable requests.
- **`POST /admin/users` — Dean account tools:** supports the backend's existing `create_user`, `set_password`, and `set_active` actions. The request body includes the corresponding fields from `backend/app/admin_users.py`. The server remains responsible for validating and enforcing the admin role.
- **`GET /health`:** exists in the backend but is not needed for the implemented screens, so the app does not call it.

All FastAPI POST calls include `Authorization: Bearer <current Supabase access token>` and JSON content type. The frontend never uses the Supabase secret key or NVIDIA API key.

### Supabase data access

Supabase Flutter calls use the authenticated user's session and existing database row-level security. Role-specific timetable queries additionally filter students to their active enrolled course IDs and teachers to their own faculty ID. The Dean can see all timetable entries under the existing policies.

| Screen/action | Existing table, RPC, or operation |
|---|---|
| Profile and role | `profiles` (with `departments` relationship) |
| AI conversation list/history | `chat_conversations`, `chat_messages` |
| Pending AI confirmation lookup | Read-only `ai_actions`, filtered to the current conversation and pending status |
| Timetable | `timetable_entries`, `student_enrollments`, with related `courses`, `classrooms`, and faculty `profiles` |
| Announcements | `announcements`, with existing course and author relationships |
| Leave request list | `leave_requests`, with existing course and student profile relationships. Mutations/reviews are requested through `/agent` so the backend's confirmation flow is preserved. |
| Message list/read receipt | `messages`; `rpc('mark_messages_read', {'p_ids': [...]})` for unread received message IDs. Sending uses the AI `send_message` action via `/agent`, which requires confirmation. |

### Role enforcement

The profile's actual `role` (`student`, `teacher`, or `admin`) drives the navigation. The frontend hides Dean account management from non-admin users, but security remains enforced by `/admin/users` and database RLS. AI tool availability and action permissions remain enforced by the backend. The frontend does not permit selecting or changing a role to gain access.

## Features pending backend support

- **Attendance:** no attendance endpoint or table is present in this backend. The backend README says attendance is handled separately. The sidebar entry explains this feature is pending; it does not display fabricated records.
- **Assignments:** no assignment endpoint or table was found. The sidebar entry explains that backend support is pending.
- **Settings:** no settings endpoint or settings table was found. The sidebar entry explains that backend support is pending.
- **Direct leave application/review form:** the frontend lists the actual leave rows. Creation, cancellation, and review are available through the backend AI tools with confirmation; there is no dedicated HTTP route for a standalone leave form.
- **Direct message composer:** message lists and read receipts are implemented. Sending is available through the AI `send_message` confirmation flow; no dedicated message-send HTTP route exists.

## Configuration and local run

Set the Supabase project URL and **publishable** key, and the existing Python API URL, at build/run time. Do not use `SUPABASE_SECRET_KEY` or `NVIDIA_API_KEY` in Flutter.

Example for Flutter Web/Desktop with the API on the same computer:

```powershell
flutter run --dart-define=SUPABASE_URL=https://your-project.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=your-publishable-key --dart-define=BACKEND_URL=http://localhost:8000
```

For the Android emulator, use `--dart-define=BACKEND_URL=http://10.0.2.2:8000` to reach the host computer. For a physical device or deployed app, use the reachable HTTPS backend URL. The backend must already be running and its Supabase project must have the migrations applied.

## Verification

- `flutter analyze` completed with **No issues found**.
- `flutter test` completed successfully: **1 widget test passed**.
- The prototype backup SHA-256 was compared with the original before `main.dart` was edited; the hashes matched.
- A live `GET http://localhost:8000/health` check timed out. The FastAPI/Supabase integration therefore could not be exercised against a running backend here. End-to-end checks require a configured Supabase project, valid user accounts, and the backend server running at `BACKEND_URL`.
- No backend files were modified.

## Follow-up frontend cleanup

- Data screens reload when navigation changes to a different section.
- Chat history can be opened on narrow screens as well as desktop layouts.
- The Dean account form checks required fields and password length before sending.
- Removed the saved prototype copy and local Flutter build/cache artifacts to keep the project tree tidy. Platform folders remain part of the Flutter project.
- These follow-up edits were not checked against a live Supabase project or backend.
- The backend URL is now optional in Flutter. Without it, the app opens on Timetable, hides AI-only Dean tools, and displays a clear paused message if the AI screen is opened.
- Added a local `DEMO_MODE` for previewing the student screens without signing in or connecting to Supabase. It uses sample timetable, announcement, leave, message, and profile data. AI and account management stay unavailable in this mode.
- Start the sample-data preview with `flutter run -d chrome --dart-define=DEMO_MODE=true` from the Flutter project folder.
