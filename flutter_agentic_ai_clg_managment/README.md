# flutter_agentic_ai_clg_managment

A new Flutter project.

## Run the AI assistant on a USB-connected Android phone (Windows)

Start the Python backend as described in [backend/README.md](backend/README.md) and leave it running on port 8000. Then connect an Android phone with USB debugging enabled and run:

```powershell
cd flutter_agentic_ai_clg_managment
.\scripts\run_android_ai.ps1
```

The script checks `http://127.0.0.1:8000/health`, forwards the phone's port 8000 to the laptop with `adb reverse`, asks for the Supabase publishable key, and launches Flutter. It uses this project's Supabase URL by default. If two phones are connected, pass the chosen ADB device ID with `-DeviceId DEVICE_ID`.

The USB forwarding rule disappears when the phone disconnects. Reconnect the phone and run the script again, or restore the rule with `adb -s DEVICE_ID reverse tcp:8000 tcp:8000` before retrying the AI request. This setup is for local development; a deployed app needs a reachable HTTPS backend URL.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
