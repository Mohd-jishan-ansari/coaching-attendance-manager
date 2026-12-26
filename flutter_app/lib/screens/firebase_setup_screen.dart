import 'package:flutter/material.dart';
import '../core/app_theme.dart';

class FirebaseSetupScreen extends StatelessWidget {
  final String? error;
  final VoidCallback onContinueOffline;

  const FirebaseSetupScreen({
    super.key,
    this.error,
    required this.onContinueOffline,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Image.asset(
                            'assets/images/app_logo.png',
                            width: 68,
                            height: 68,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Connect Firebase to Go Live',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Cloud sync & Student Login need your Firebase config file (free Spark plan).',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 18),
                      const _StepTile(
                        number: '1',
                        text: 'Create a free Firebase project at console.firebase.google.com',
                      ),
                      const _StepTile(
                        number: '2',
                        text:
                            'Add Android app with package ID:\nin.brightpath.coachingattendance',
                      ),
                      const _StepTile(
                        number: '3',
                        text:
                            'Download google-services.json and place it inside:\nflutter_app/android/app/google-services.json',
                      ),
                      const _StepTile(
                        number: '4',
                        text:
                            'Enable Email/Password Auth & Cloud Firestore, paste firestore.rules, and rebuild the app.',
                      ),
                      if (error != null && error!.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.holidayAmber.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Details: $error',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: onContinueOffline,
                        icon: const Icon(Icons.phone_android_rounded),
                        label: const Text('Open Offline Mode (Existing Phone Data)'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  final String number;
  final String text;

  const _StepTile({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: AppColors.primaryBlue.withValues(alpha: 0.14),
            child: Text(
              number,
              style: const TextStyle(
                color: AppColors.primaryBlue,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
