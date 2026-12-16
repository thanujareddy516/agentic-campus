# Publishing Apple updates

The app checks the repository's `apple-updates.json` on the main branch when the signed-in dashboard opens. Profile & settings also offers a manual check. A null entry keeps prompts off for that platform.

1. Build the release. The build workflow uses the GitHub run number as the build number. For local builds, pass `--build-number` to Flutter. Use a three-part version and an integer build number.
2. Distribute the signed app. Use TestFlight or the App Store for iOS. For Mac, use either Apple channel or a signed, notarized DMG or ZIP published as a GitHub release asset in this repository. Keep Mac-only releases separate from the latest Android release. CI artifacts alone do not publish updates.
3. Verify the link on a device, then update only the corresponding entry in the root JSON file on main. Match the distributed version and build exactly. The app compares version components first and then build numbers. Users on the current version can still read notes through the manual check.

Example with a placeholder TestFlight invite:

```json
{
  "ios": {
    "version": "1.0.1",
    "build": 78,
    "url": "https://testflight.apple.com/join/REPLACE_ME",
    "notes": "Bluetooth check-in now works with Mac teachers."
  },
  "macos": null
}
```

Use the same fields for macOS. GitHub links must follow `https://github.com/thanujareddy516/agentic-campus/releases/download/TAG/Univerze.dmg`. Update now opens the destination. Installation remains under user control.
