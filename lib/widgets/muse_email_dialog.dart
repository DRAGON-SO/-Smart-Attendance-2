import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_strings.dart';
import '../state/app_provider.dart';

/// Asks the user for his own Muse email (first use), validates the
/// format, saves it in the app, and returns it. Returns null if he
/// cancels. The address can be changed later from Settings.
Future<String?> showMuseEmailDialog(BuildContext context) async {
  final s = AppStrings.of(context);
  final provider = context.read<AppProvider>();
  final ctrl = TextEditingController(text: provider.museEmail);
  String? error;

  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        icon: const Icon(Icons.mark_email_read_rounded),
        title: Text(s.museEmailTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.museEmailHint, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: s.museEmailLabel,
                hintText: 'muse-yourname@muse.ai',
                errorText: error,
                prefixIcon: const Icon(Icons.alternate_email_rounded),
              ),
              onChanged: (_) {
                if (error != null) setState(() => error = null);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(s.cancel),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              final value = ctrl.text.trim();
              if (!AppProvider.isValidEmail(value)) {
                setState(() => error = s.museEmailInvalid);
                return;
              }
              await provider.setMuseEmail(value);
              if (dialogContext.mounted) {
                Navigator.pop(dialogContext, value);
              }
            },
            icon: const Icon(Icons.save_rounded, size: 18),
            label: Text(s.save),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
  return result;
}

/// Returns the saved Muse email, asking for it first if none is saved
/// yet. Returns null if the user cancels the first-use dialog.
Future<String?> ensureMuseEmail(BuildContext context) async {
  final saved = context.read<AppProvider>().museEmail.trim();
  if (saved.isNotEmpty && AppProvider.isValidEmail(saved)) return saved;
  return showMuseEmailDialog(context);
}
