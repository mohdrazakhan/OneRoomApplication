// lib/screens/profile/change_password_dialog.dart
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';

void showChangePasswordDialog(BuildContext context) {
  const Color surface = Color(0xFFF8FAFF);
  const Color inner = Color(0xFFEEF2FA);
  const Color accent = Color(0xFF6C63FF);
  const Color accentSoft = Color(0xFFECEBFF);
  const Color textPrimary = Color(0xFF1F2433);
  const Color textSecondary = Color(0xFF667085);

  final currentPasswordController = TextEditingController();
  final newPasswordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  final formKey = GlobalKey<FormState>();
  bool obscureCurrent = true;
  bool obscureNew = true;
  bool obscureConfirm = true;
  bool isSaving = false;
  String? errorMessage;

  InputDecoration buildDecoration({
    required String label,
    required bool obscure,
    required VoidCallback onToggle,
  }) {
    return InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      filled: true,
      fillColor: inner,
      errorMaxLines: 2,
      labelStyle: const TextStyle(
        color: accent,
        fontWeight: FontWeight.w600,
        fontSize: 13.5,
      ),
      prefixIcon: const Icon(Icons.lock_outline_rounded, color: accent, size: 20),
      suffixIcon: IconButton(
        icon: Icon(
          obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          color: textSecondary,
          size: 20,
        ),
        onPressed: onToggle,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.9)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.9)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.3),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
    );
  }

  showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: const Color(0xFFE6ECF7),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14),
                offset: const Offset(0, 12),
                blurRadius: 28,
              ),
            ],
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: accentSoft,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.lock_reset_rounded,
                              color: accent,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Change Password',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: textPrimary,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Min 6 chars: A-Z, a-z, 0-9 & 1 symbol',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      if (errorMessage != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.redAccent.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            errorMessage!,
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: currentPasswordController,
                        obscureText: obscureCurrent,
                        decoration: buildDecoration(
                          label: 'Current Password',
                          obscure: obscureCurrent,
                          onToggle: () =>
                              setState(() => obscureCurrent = !obscureCurrent),
                        ),
                        validator: (val) => val == null || val.isEmpty
                            ? 'Enter current password'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: newPasswordController,
                        obscureText: obscureNew,
                        decoration: buildDecoration(
                          label: 'New Password',
                          obscure: obscureNew,
                          onToggle: () =>
                              setState(() => obscureNew = !obscureNew),
                        ),
                        validator: (val) {
                          if (val == null || val.isEmpty) {
                            return 'Enter new password';
                          }
                          if (val.length < 6) {
                            return 'Password must be at least 6 characters';
                          }
                          if (!RegExp(r'[A-Z]').hasMatch(val)) {
                            return 'Include at least 1 uppercase letter (A-Z)';
                          }
                          if (!RegExp(r'[a-z]').hasMatch(val)) {
                            return 'Include at least 1 lowercase letter (a-z)';
                          }
                          if (!RegExp(r'[0-9]').hasMatch(val)) {
                            return 'Include at least 1 number (0-9)';
                          }
                          if (!RegExp(r'[^A-Za-z0-9]').hasMatch(val)) {
                            return 'Include at least 1 special character (e.g. @, #, !)';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: confirmPasswordController,
                        obscureText: obscureConfirm,
                        decoration: buildDecoration(
                          label: 'Confirm New Password',
                          obscure: obscureConfirm,
                          onToggle: () =>
                              setState(() => obscureConfirm = !obscureConfirm),
                        ),
                        validator: (val) {
                          if (val == null || val.isEmpty) {
                            return 'Confirm new password';
                          }
                          if (val != newPasswordController.text) {
                            return 'Passwords don\'t match';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            style: TextButton.styleFrom(
                              foregroundColor: textSecondary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                            ),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: isSaving
                                ? null
                                : () async {
                                    if (!formKey.currentState!.validate()) {
                                      return;
                                    }
                                    setState(() {
                                      isSaving = true;
                                      errorMessage = null;
                                    });
                                    try {
                                      await context
                                          .read<AuthProvider>()
                                          .changePassword(
                                            currentPasswordController.text,
                                            newPasswordController.text,
                                          );

                                      if (context.mounted) {
                                        Navigator.pop(context);
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Password changed successfully!',
                                            ),
                                            backgroundColor: Colors.green,
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        String message = e
                                            .toString()
                                            .replaceFirst('Exception: ', '');
                                        if (e is FirebaseAuthException) {
                                          switch (e.code) {
                                            case 'wrong-password':
                                            case 'invalid-credential':
                                              message =
                                                  'Current password is incorrect.';
                                              break;
                                            case 'weak-password':
                                              message =
                                                  'New password is too weak.';
                                              break;
                                            case 'requires-recent-login':
                                              message =
                                                  'Please sign out and sign in again to change your password.';
                                              break;
                                            case 'network-request-failed':
                                              message =
                                                  'No internet connection. Please try again.';
                                              break;
                                            default:
                                              message =
                                                  'Could not change password. Please try again.';
                                          }
                                        }
                                        setState(() {
                                          isSaving = false;
                                          errorMessage = message;
                                        });
                                      }
                                    }
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Update',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
  );
}
