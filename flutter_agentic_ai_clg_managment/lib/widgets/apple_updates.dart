// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/apple_updates.dart';

Future<void> checkAppleUpdates(
  BuildContext context, {
  bool manual = false,
}) async {
  AppleVersion current;
  AppleRelease? release;
  try {
    current = await AppleVersion.installed();
    release = await AppleRelease.latest();
  } catch (_) {
    if (context.mounted && manual) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not check for updates. Please try again.'),
        ),
      );
    }
    return;
  }
  if (!context.mounted) return;
  final newer = release != null && release.version.compareTo(current) > 0;
  if (!manual && !newer) return;
  final showNotes =
      release != null &&
      release.version.compareTo(current) >= 0 &&
      release.notes.isNotEmpty;
  final open = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(newer ? 'Update available' : 'App updates'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Installed version $current'),
            const SizedBox(height: 12),
            Text(
              newer
                  ? 'Univerze ${release!.version} is available.'
                  : release == null
                  ? 'No release has been published for this platform yet.'
                  : 'You’re up to date.',
            ),
            if (showNotes) ...[
              const SizedBox(height: 16),
              Text('What’s new', style: Theme.of(dialog).textTheme.titleMedium),
              Text(release!.notes),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(newer ? 'Later' : 'Close'),
        ),
        if (newer)
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Update now'),
          ),
      ],
    ),
  );
  if (open != true || release == null || !context.mounted) return;
  try {
    if (await launchUrl(release.url, mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {
    // The OS may have no available handler for this link.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not open the update link. Try again later.'),
      ),
    );
  }
}

class AppleUpdateTile extends StatefulWidget {
  const AppleUpdateTile({super.key});

  @override
  State<AppleUpdateTile> createState() => _AppleUpdateTileState();
}

class _AppleUpdateTileState extends State<AppleUpdateTile> {
  final version = AppleVersion.installed();
  bool checking = false;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.system_update),
    title: Text(checking ? 'Checking for updates…' : 'Check for updates'),
    subtitle: FutureBuilder<AppleVersion>(
      future: version,
      builder: (_, snapshot) =>
          Text(snapshot.hasData ? 'Version ${snapshot.data}' : 'Univerze'),
    ),
    trailing: const Icon(Icons.chevron_right),
    onTap: checking
        ? null
        : () async {
            setState(() => checking = true);
            try {
              await checkAppleUpdates(context, manual: true);
            } finally {
              if (mounted) setState(() => checking = false);
            }
          },
  );
}
