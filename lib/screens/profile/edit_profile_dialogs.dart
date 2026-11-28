// lib/screens/profile/edit_profile_dialogs.dart
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../models/user_profile.dart';

class _DialogPalette {
  static const Color surface = Color(0xFFF8FAFF);
  static const Color inner = Color(0xFFEEF2FA);
  static const Color accent = Color(0xFF6C63FF);
  static const Color accentSoft = Color(0xFFECEBFF);
  static const Color textPrimary = Color(0xFF1F2433);
  static const Color textSecondary = Color(0xFF667085);
  static const Color shadowDark = Color(0xFFD5DCEB);
}

Widget _buildClayGlassDialog({
  required BuildContext context,
  required IconData icon,
  required String title,
  String? subtitle,
  required Widget content,
  required List<Widget> actions,
}) {
  return Dialog(
    backgroundColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    child: Container(
      constraints: const BoxConstraints(maxWidth: 420),
      decoration: BoxDecoration(
        color: _DialogPalette.surface,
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _DialogPalette.accentSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: _DialogPalette.accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: _DialogPalette.textPrimary,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _DialogPalette.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            content,
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: actions,
            ),
          ],
        ),
      ),
    ),
  );
}

InputDecoration _clayInputDecoration({
  required String label,
  String? hint,
  String? helper,
  String? errorText,
  IconData? prefixIcon,
  Widget? suffixIcon,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helper,
    helperMaxLines: 2,
    hintMaxLines: 2,
    errorText: errorText,
    errorMaxLines: 2,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    filled: true,
    fillColor: _DialogPalette.inner,
    prefixIcon: prefixIcon != null
        ? Icon(prefixIcon, color: _DialogPalette.accent, size: 20)
        : null,
    suffixIcon: suffixIcon,
    labelStyle: const TextStyle(
      color: _DialogPalette.accent,
      fontWeight: FontWeight.w600,
      fontSize: 14,
    ),
    hintStyle: const TextStyle(
      color: _DialogPalette.textSecondary,
      fontSize: 13.5,
    ),
    helperStyle: const TextStyle(
      color: _DialogPalette.textSecondary,
      fontSize: 12,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
      borderSide: const BorderSide(color: _DialogPalette.accent, width: 1.5),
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

Widget _clayCancelButton(BuildContext context) {
  return TextButton(
    onPressed: () => Navigator.pop(context),
    style: TextButton.styleFrom(
      foregroundColor: _DialogPalette.textSecondary,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
    child: const Text(
      'Cancel',
      style: TextStyle(fontWeight: FontWeight.w600),
    ),
  );
}

Widget _clayPrimaryButton({
  required String label,
  required VoidCallback? onPressed,
  bool isLoading = false,
}) {
  return FilledButton(
    onPressed: isLoading ? null : onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: _DialogPalette.accent,
      foregroundColor: Colors.white,
      disabledBackgroundColor: _DialogPalette.shadowDark,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    child: isLoading
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
  );
}

void showEditNameDialog(BuildContext context, UserProfile profile) {
  final controller = TextEditingController(text: profile.displayName ?? '');
  const int maxWords = 3;
  const int maxChars = 30;
  String? errorText;
  bool isSaving = false;

  showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) {
        final words = controller.text
            .trim()
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .length;

        return _buildClayGlassDialog(
          context: context,
          icon: Icons.person_outline_rounded,
          title: 'Edit Display Name',
          subtitle: 'Keep your name short and recognizable',
          content: TextField(
            controller: controller,
            maxLength: maxChars,
            onChanged: (_) => setDialogState(() => errorText = null),
            decoration: _clayInputDecoration(
              label: 'Display Name',
              hint: 'Enter your name',
              helper: 'Words: $words of $maxWords maximum',
              errorText: errorText,
              prefixIcon: Icons.badge_outlined,
            ),
            autofocus: true,
          ),
          actions: [
            _clayCancelButton(context),
            const SizedBox(width: 8),
            _clayPrimaryButton(
              label: 'Save',
              isLoading: isSaving,
              onPressed: () async {
                final name = controller.text.trim();
                if (name.isEmpty) {
                  setDialogState(() => errorText = 'Name cannot be empty');
                  return;
                }
                final wordCount = name
                    .split(RegExp(r'\s+'))
                    .where((w) => w.isNotEmpty)
                    .length;
                if (wordCount > maxWords) {
                  setDialogState(
                    () => errorText = 'Maximum $maxWords words allowed',
                  );
                  return;
                }

                setDialogState(() => isSaving = true);
                try {
                  await context.read<AuthProvider>().updateProfile({
                    'displayName': name,
                  });
                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Name updated successfully!'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    setDialogState(() {
                      isSaving = false;
                      errorText = e.toString();
                    });
                  }
                }
              },
            ),
          ],
        );
      },
    ),
  );
}

void showEditTaglineDialog(BuildContext context, UserProfile profile) {
  final controller = TextEditingController(text: profile.tagline ?? '');
  bool isSaving = false;
  String? errorText;

  showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => _buildClayGlassDialog(
        context: context,
        icon: Icons.format_quote_rounded,
        title: 'Edit Tagline',
        subtitle: 'Share a short note with your roommates',
        content: TextField(
          controller: controller,
          maxLength: 100,
          maxLines: 2,
          minLines: 1,
          onChanged: (_) => setDialogState(() => errorText = null),
          decoration: _clayInputDecoration(
            label: 'Tagline',
            hint: 'e.g., Loves cooking and keeping the room tidy',
            errorText: errorText,
          ),
          autofocus: true,
        ),
        actions: [
          _clayCancelButton(context),
          const SizedBox(width: 8),
          _clayPrimaryButton(
            label: 'Save',
            isLoading: isSaving,
            onPressed: () async {
              final tagline = controller.text.trim();
              setDialogState(() => isSaving = true);
              try {
                await context.read<AuthProvider>().updateProfile({
                  'tagline': tagline.isEmpty ? null : tagline,
                });
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Tagline updated successfully!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  setDialogState(() {
                    isSaving = false;
                    errorText = e.toString();
                  });
                }
              }
            },
          ),
        ],
      ),
    ),
  );
}

void showEditPhoneDialog(BuildContext context, UserProfile profile) {
  final phoneController = TextEditingController(
    text: profile.phoneNumber ?? '',
  );
  final otpController = TextEditingController();
  bool otpSent = false;
  bool isLoading = false;
  String? verificationId;
  String? formattedPhone;
  String? errorText;

  String normalizePhone(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (cleaned.startsWith('+')) return cleaned;
    if (cleaned.length == 10) return '+91$cleaned';
    return '+$cleaned';
  }

  String friendlyPhoneAuthError(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'invalid-verification-code':
        case 'invalid-verification-id':
          return 'Invalid OTP. Please check the 6-digit code and try again.';
        case 'session-expired':
        case 'code-expired':
          return 'OTP expired. Please tap Resend OTP to get a new code.';
        case 'credential-already-in-use':
        case 'account-exists-with-different-credential':
        case 'email-already-in-use':
          return 'This phone number is already registered with another account.';
        case 'provider-already-linked':
          return 'A phone number is already linked to your account.';
        case 'invalid-phone-number':
          return 'Invalid phone number. Please enter a valid number with country code.';
        case 'too-many-requests':
        case 'quota-exceeded':
          return 'Too many attempts. Please wait a few minutes and try again.';
        case 'network-request-failed':
          return 'Network error. Please check your internet connection and try again.';
        case 'requires-recent-login':
          return 'Please sign out and sign in again before updating your phone number.';
        case 'app-not-authorized':
          return 'Phone verification is not authorized on this build. Please try again later.';
        default:
          return 'Could not verify phone number. Please try again.';
      }
    }
    final msg = error.toString().toLowerCase();
    if (msg.contains('invalid-verification-code')) {
      return 'Invalid OTP. Please check the 6-digit code and try again.';
    }
    if (msg.contains('session-expired') || msg.contains('expired')) {
      return 'OTP expired. Please tap Resend OTP to get a new code.';
    }
    if (msg.contains('credential-already-in-use') ||
        msg.contains('already registered')) {
      return 'This phone number is already registered with another account.';
    }
    return 'Something went wrong. Please try again.';
  }

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => _buildClayGlassDialog(
        context: dialogContext,
        icon: Icons.phone_outlined,
        title: otpSent ? 'Verify OTP' : 'Verify Phone Number',
        subtitle: otpSent
            ? 'Enter the 6-digit code sent to $formattedPhone'
            : 'Add your mobile number and verify it with OTP',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!otpSent)
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                onChanged: (_) => setDialogState(() => errorText = null),
                decoration: _clayInputDecoration(
                  label: 'Mobile Number',
                  hint: '+91 9876543210',
                  helper: 'Include country code (10 digits defaults to +91)',
                  errorText: errorText,
                  prefixIcon: Icons.phone_outlined,
                ),
                autofocus: true,
              )
            else ...[
              TextField(
                controller: otpController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                onChanged: (_) => setDialogState(() => errorText = null),
                decoration: _clayInputDecoration(
                  label: '6-Digit OTP',
                  hint: 'Enter OTP code',
                  errorText: errorText,
                  prefixIcon: Icons.lock_clock_outlined,
                ),
                autofocus: true,
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: isLoading
                        ? null
                        : () => setDialogState(() {
                            otpSent = false;
                            otpController.clear();
                            errorText = null;
                          }),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Change Number'),
                    style: TextButton.styleFrom(
                      foregroundColor: _DialogPalette.accent,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: isLoading || formattedPhone == null
                        ? null
                        : () async {
                            setDialogState(() {
                              isLoading = true;
                              errorText = null;
                            });
                            try {
                              final auth = dialogContext.read<AuthProvider>();
                              await auth.sendPhoneVerificationCode(
                                phoneNumber: formattedPhone!,
                                verificationCompleted: (credential) async {
                                  try {
                                    await auth.verifyAndUpdatePhoneNumber(
                                      credential: credential,
                                      phoneNumber: formattedPhone!,
                                    );
                                    if (dialogContext.mounted) {
                                      Navigator.pop(dialogContext);
                                      ScaffoldMessenger.of(dialogContext)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Phone number verified and saved!',
                                          ),
                                          backgroundColor: Colors.green,
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    if (dialogContext.mounted) {
                                      setDialogState(() {
                                        isLoading = false;
                                        errorText = friendlyPhoneAuthError(e);
                                      });
                                    }
                                  }
                                },
                                verificationFailed: (e) {
                                  if (dialogContext.mounted) {
                                    setDialogState(() {
                                      isLoading = false;
                                      errorText = friendlyPhoneAuthError(e);
                                    });
                                  }
                                },
                                codeSent: (verId, _) {
                                  if (dialogContext.mounted) {
                                    setDialogState(() {
                                      verificationId = verId;
                                      isLoading = false;
                                    });
                                    ScaffoldMessenger.of(dialogContext)
                                        .showSnackBar(
                                      const SnackBar(
                                        content: Text('OTP resent!'),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                  }
                                },
                                codeAutoRetrievalTimeout: (verId) {
                                  verificationId = verId;
                                },
                              );
                            } catch (e) {
                              if (dialogContext.mounted) {
                                setDialogState(() {
                                  isLoading = false;
                                  errorText = friendlyPhoneAuthError(e);
                                });
                              }
                            }
                          },
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Resend OTP'),
                    style: TextButton.styleFrom(
                      foregroundColor: _DialogPalette.accent,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        actions: [
          _clayCancelButton(dialogContext),
          const SizedBox(width: 8),
          if (!otpSent)
            _clayPrimaryButton(
              label: 'Send OTP',
              isLoading: isLoading,
              onPressed: () async {
                final raw = phoneController.text.trim();
                if (raw.isEmpty) {
                  setDialogState(
                    () => errorText = 'Please enter your mobile number',
                  );
                  return;
                }
                final normalized = normalizePhone(raw);
                if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(normalized)) {
                  setDialogState(
                    () => errorText =
                        'Enter a valid number with country code (e.g. +919876543210)',
                  );
                  return;
                }

                setDialogState(() {
                  isLoading = true;
                  errorText = null;
                  formattedPhone = normalized;
                });

                try {
                  final auth = dialogContext.read<AuthProvider>();
                  await auth.sendPhoneVerificationCode(
                    phoneNumber: normalized,
                    verificationCompleted: (credential) async {
                      try {
                        await auth.verifyAndUpdatePhoneNumber(
                          credential: credential,
                          phoneNumber: normalized,
                        );
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Phone number verified and saved!',
                              ),
                              backgroundColor: Colors.green,
                            ),
                          );
                        }
                      } catch (e) {
                        if (dialogContext.mounted) {
                          setDialogState(() {
                            isLoading = false;
                            errorText = friendlyPhoneAuthError(e);
                          });
                        }
                      }
                    },
                    verificationFailed: (e) {
                      if (dialogContext.mounted) {
                        setDialogState(() {
                          isLoading = false;
                          errorText = friendlyPhoneAuthError(e);
                        });
                      }
                    },
                    codeSent: (verId, _) {
                      if (dialogContext.mounted) {
                        setDialogState(() {
                          verificationId = verId;
                          otpSent = true;
                          isLoading = false;
                        });
                      }
                    },
                    codeAutoRetrievalTimeout: (verId) {
                      verificationId = verId;
                    },
                  );
                } catch (e) {
                  if (dialogContext.mounted) {
                    setDialogState(() {
                      isLoading = false;
                      errorText = friendlyPhoneAuthError(e);
                    });
                  }
                }
              },
            )
          else
            _clayPrimaryButton(
              label: 'Verify & Save',
              isLoading: isLoading,
              onPressed: () async {
                final smsCode = otpController.text.trim();
                if (smsCode.length < 6) {
                  setDialogState(() => errorText = 'Enter the 6-digit OTP');
                  return;
                }
                if (verificationId == null) {
                  setDialogState(
                    () => errorText = 'OTP expired. Please tap Resend OTP.',
                  );
                  return;
                }

                setDialogState(() {
                  isLoading = true;
                  errorText = null;
                });

                try {
                  final credential = PhoneAuthProvider.credential(
                    verificationId: verificationId!,
                    smsCode: smsCode,
                  );
                  await dialogContext
                      .read<AuthProvider>()
                      .verifyAndUpdatePhoneNumber(
                        credential: credential,
                        phoneNumber: formattedPhone!,
                      );
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text('Phone number verified and saved!'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                } catch (e) {
                  if (dialogContext.mounted) {
                    setDialogState(() {
                      isLoading = false;
                      errorText = friendlyPhoneAuthError(e);
                    });
                  }
                }
              },
            ),
        ],
      ),
    ),
  );
}

void showEditDOBDialog(BuildContext context, UserProfile profile) async {
  final initialDate = profile.dateOfBirth ?? DateTime(2000);

  final picked = await showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: DateTime(1900),
    lastDate: DateTime.now(),
    helpText: 'Select Date of Birth',
  );

  if (picked != null && context.mounted) {
    try {
      await context.read<AuthProvider>().updateProfile({'dateOfBirth': picked});
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Date of birth updated successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }
}

void showEditGenderDialog(BuildContext context, UserProfile profile) {
  const options = ['Male', 'Female', 'Other', 'Prefer not to say'];
  String? selectedGender = options.contains(profile.gender)
      ? profile.gender
      : null;
  bool isSaving = false;

  showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => _buildClayGlassDialog(
        context: context,
        icon: Icons.wc_outlined,
        title: 'Select Gender',
        subtitle: 'Choose your preferred option',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: options.map((option) {
            final isSelected = selectedGender == option;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () => setDialogState(() => selectedGender = option),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? _DialogPalette.accentSoft
                        : _DialogPalette.inner,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected
                          ? _DialogPalette.accent
                          : Colors.white.withValues(alpha: 0.9),
                      width: 1.4,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isSelected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: isSelected
                            ? _DialogPalette.accent
                            : _DialogPalette.textSecondary,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          option,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: _DialogPalette.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        actions: [
          _clayCancelButton(context),
          const SizedBox(width: 8),
          _clayPrimaryButton(
            label: 'Save',
            isLoading: isSaving,
            onPressed: selectedGender == null
                ? null
                : () async {
                    setDialogState(() => isSaving = true);
                    try {
                      await context.read<AuthProvider>().updateProfile({
                        'gender': selectedGender,
                      });
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Gender updated successfully!'),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        setDialogState(() => isSaving = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Error: $e'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  },
          ),
        ],
      ),
    ),
  );
}
