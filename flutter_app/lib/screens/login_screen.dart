import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/auth_provider.dart';
import '../widgets/common_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();

  // Role tab: admin | student
  String _selectedRole = 'admin';
  bool _isRegisteringInstitute = false;

  // Admin fields
  final _instituteCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController(text: 'admin');
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  // Student fields
  final _instituteCodeCtrl = TextEditingController();
  final _studentLoginIdCtrl = TextEditingController();
  final _studentPasswordCtrl = TextEditingController();

  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final savedCode = await auth.getSavedInstituteCode();
      final savedId = await auth.getSavedStudentLoginId();
      if (!mounted) return;
      if (savedCode != null && savedCode.isNotEmpty) {
        _instituteCodeCtrl.text = savedCode;
      }
      if (savedId != null && savedId.isNotEmpty) {
        _studentLoginIdCtrl.text = savedId;
      }
    });
  }

  @override
  void dispose() {
    _instituteCtrl.dispose();
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _instituteCodeCtrl.dispose();
    _studentLoginIdCtrl.dispose();
    _studentPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();

    bool ok;
    if (_selectedRole == 'student' && auth.supportsStudentLogin) {
      ok = await auth.loginStudent(
        instituteCode: _instituteCodeCtrl.text,
        loginId: _studentLoginIdCtrl.text,
        password: _studentPasswordCtrl.text,
      );
    } else if (auth.isFirebaseMode) {
      if (_isRegisteringInstitute) {
        ok = await auth.registerAdminCloud(
          instituteName: _instituteCtrl.text,
          name: _usernameCtrl.text,
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );
      } else {
        ok = await auth.loginAdminCloud(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );
      }
    } else if (auth.needsSetup) {
      ok = await auth.setupInitialAdmin(
        instituteName: _instituteCtrl.text,
        username: _usernameCtrl.text,
        password: _passwordCtrl.text,
      );
    } else {
      ok = await auth.login(_usernameCtrl.text, _passwordCtrl.text);
    }

    if (!ok && mounted && auth.error != null) {
      showErrorSnackBar(context, auth.error!);
    }
  }

  void _openResetPasswordDialog() {
    final ctrl = TextEditingController(text: _emailCtrl.text.trim());
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Admin Password'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Admin Email',
            hintText: 'teacher@example.com',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final email = ctrl.text.trim();
              if (!email.contains('@')) return;
              Navigator.of(ctx).pop();
              try {
                await context.read<AuthProvider>().sendPasswordReset(email);
                if (mounted) {
                  showSuccessSnackBar(context, 'Password reset email sent to $email');
                }
              } catch (e) {
                if (mounted) showErrorSnackBar(context, e.toString());
              }
            },
            child: const Text('Send Link'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isFirebase = auth.isFirebaseMode;
    final isSetup = !isFirebase && auth.needsSetup;
    final isStudentMode = auth.supportsStudentLogin && _selectedRole == 'student';

    final title = isStudentMode
        ? 'Student Portal Login'
        : isSetup || (isFirebase && _isRegisteringInstitute)
            ? 'Set Up Your Institute'
            : 'Coaching Attendance Manager';

    final subtitle = isStudentMode
        ? 'Request your daily attendance & check fee / holiday status'
        : isFirebase
            ? (_isRegisteringInstitute
                ? 'Create your coaching cloud account & get your unique Institute Code'
                : 'Sign in to access all your coaching data from any device')
            : isSetup
                ? 'Create your coaching name & admin password. All data stays privately on this device.'
                : 'Sign in with your teacher admin account';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Image.asset(
                              'assets/images/app_logo.png',
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                          textAlign: TextAlign.center,
                        ),
                        if (auth.supportsStudentLogin) ...[
                          const SizedBox(height: 18),
                          SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(
                                value: 'admin',
                                label: Text('Admin / Teacher'),
                                icon: Icon(Icons.admin_panel_settings_outlined),
                              ),
                              ButtonSegment(
                                value: 'student',
                                label: Text('Student'),
                                icon: Icon(Icons.school_outlined),
                              ),
                            ],
                            selected: {_selectedRole},
                            onSelectionChanged: (s) {
                              auth.clearError();
                              setState(() {
                                _selectedRole = s.first;
                              });
                            },
                          ),
                        ],
                        const SizedBox(height: 20),

                        // -------- Student Login Fields --------
                        if (isStudentMode) ...[
                          TextFormField(
                            controller: _instituteCodeCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Institute Code *',
                              hintText: 'e.g. BRP42X (from your teacher)',
                              prefixIcon: Icon(Icons.tag_rounded),
                            ),
                            textInputAction: TextInputAction.next,
                            validator: (v) {
                              if (v == null || v.trim().length < 4) {
                                return 'Enter Institute Code';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _studentLoginIdCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Student ID / Phone / Email *',
                              hintText: 'Provided by your teacher',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                            textInputAction: TextInputAction.next,
                            validator: (v) {
                              if (v == null || v.trim().length < 3) {
                                return 'Enter your Student ID or phone';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _studentPasswordCtrl,
                            obscureText: _obscurePassword,
                            decoration: InputDecoration(
                              labelText: 'Password / PIN *',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () =>
                                    setState(() => _obscurePassword = !_obscurePassword),
                              ),
                            ),
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            validator: (v) {
                              if (v == null || v.length < 6) {
                                return 'Enter password / PIN (min 6 chars)';
                              }
                              return null;
                            },
                          ),
                        ]
                        // -------- Firebase Admin Login / Register Fields --------
                        else if (isFirebase) ...[
                          if (_isRegisteringInstitute) ...[
                            TextFormField(
                              controller: _instituteCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Coaching / Institution Name *',
                                hintText: 'e.g. BrightPath Coaching Classes',
                                prefixIcon: Icon(Icons.apartment_outlined),
                              ),
                              textInputAction: TextInputAction.next,
                              validator: (v) {
                                if (v == null || v.trim().length < 2) {
                                  return 'Enter your coaching name';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _usernameCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Admin / Teacher Name *',
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                              textInputAction: TextInputAction.next,
                              validator: (v) {
                                if (v == null || v.trim().length < 2) {
                                  return 'Enter your name';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                          ],
                          TextFormField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Admin Email *',
                              hintText: 'teacher@example.com',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                            textInputAction: TextInputAction.next,
                            validator: (v) {
                              if (v == null || !v.trim().contains('@')) {
                                return 'Enter a valid email address';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _passwordCtrl,
                            obscureText: _obscurePassword,
                            decoration: InputDecoration(
                              labelText: _isRegisteringInstitute
                                  ? 'Create Password (min 6 chars)'
                                  : 'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () =>
                                    setState(() => _obscurePassword = !_obscurePassword),
                              ),
                            ),
                            textInputAction: _isRegisteringInstitute
                                ? TextInputAction.next
                                : TextInputAction.done,
                            onFieldSubmitted: _isRegisteringInstitute ? null : (_) => _submit(),
                            validator: (v) {
                              if (v == null || v.isEmpty) {
                                return 'Please enter password';
                              }
                              if (_isRegisteringInstitute && v.length < 6) {
                                return 'Minimum 6 characters required';
                              }
                              return null;
                            },
                          ),
                          if (_isRegisteringInstitute) ...[
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _confirmPasswordCtrl,
                              obscureText: _obscurePassword,
                              decoration: const InputDecoration(
                                labelText: 'Confirm Password',
                                prefixIcon: Icon(Icons.lock_reset_outlined),
                              ),
                              onFieldSubmitted: (_) => _submit(),
                              validator: (v) {
                                if (v != _passwordCtrl.text) {
                                  return 'Passwords do not match';
                                }
                                return null;
                              },
                            ),
                          ] else ...[
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _openResetPasswordDialog,
                                child: const Text('Forgot Password?'),
                              ),
                            ),
                          ],
                        ]
                        // -------- Legacy Offline / MySQL Mode --------
                        else ...[
                          if (isSetup) ...[
                            TextFormField(
                              controller: _instituteCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Coaching / Institution Name *',
                                hintText: 'e.g. BrightPath Coaching Classes',
                                prefixIcon: Icon(Icons.apartment_outlined),
                              ),
                              textInputAction: TextInputAction.next,
                              validator: (v) {
                                if (v == null || v.trim().length < 2) {
                                  return 'Enter your coaching or institution name';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                          ],
                          TextFormField(
                            controller: _usernameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Admin Username',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                            textInputAction: TextInputAction.next,
                            validator: (v) {
                              if (v == null || v.trim().length < 3) {
                                return 'Enter username (min 3 characters)';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _passwordCtrl,
                            obscureText: _obscurePassword,
                            decoration: InputDecoration(
                              labelText: isSetup ? 'Create Password (min 6 chars)' : 'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () =>
                                    setState(() => _obscurePassword = !_obscurePassword),
                              ),
                            ),
                            textInputAction:
                                isSetup ? TextInputAction.next : TextInputAction.done,
                            onFieldSubmitted: isSetup ? null : (_) => _submit(),
                            validator: (v) {
                              if (v == null || v.isEmpty) {
                                return 'Please enter password';
                              }
                              if (isSetup && v.length < 6) {
                                return 'Minimum 6 characters required';
                              }
                              return null;
                            },
                          ),
                          if (isSetup) ...[
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _confirmPasswordCtrl,
                              obscureText: _obscurePassword,
                              decoration: const InputDecoration(
                                labelText: 'Confirm Password',
                                prefixIcon: Icon(Icons.lock_reset_outlined),
                              ),
                              onFieldSubmitted: (_) => _submit(),
                              validator: (v) {
                                if (v != _passwordCtrl.text) {
                                  return 'Passwords do not match';
                                }
                                return null;
                              },
                            ),
                          ],
                        ],

                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: auth.isLoading ? null : _submit,
                          icon: auth.isLoading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  isSetup || (isFirebase && !isStudentMode && _isRegisteringInstitute)
                                      ? Icons.check_circle_outline
                                      : Icons.login,
                                ),
                          label: Text(
                            auth.isLoading
                                ? 'Please wait...'
                                : isStudentMode
                                    ? 'Sign In as Student'
                                    : (isFirebase && _isRegisteringInstitute)
                                        ? 'Create Institute Account'
                                        : isSetup
                                            ? 'Save & Start'
                                            : 'Sign In',
                          ),
                        ),
                        if (isFirebase && !isStudentMode) ...[
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: () {
                              auth.clearError();
                              setState(() {
                                _isRegisteringInstitute = !_isRegisteringInstitute;
                              });
                            },
                            child: Text(
                              _isRegisteringInstitute
                                  ? 'Already have an institute account? Sign In'
                                  : 'New coaching? Create Institute Account',
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isFirebase
                                ? AppColors.presentGreen.withValues(alpha: 0.08)
                                : Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                                    .withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            isFirebase
                                ? (isStudentMode
                                    ? 'Your attendance is only confirmed after your teacher approves it.'
                                    : 'Firebase Cloud Sync · Access your coaching data on any device')
                                : kIsWeb
                                    ? 'Connected to MySQL backend'
                                    : 'Offline Mode · Data is stored privately on this phone',
                            style: Theme.of(context).textTheme.bodySmall,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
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
