// lib/screens/profile/report_bug_screen.dart
import 'dart:io' show File;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../utils/image_compressor.dart';

class ReportBugScreen extends StatefulWidget {
  const ReportBugScreen({super.key});

  @override
  State<ReportBugScreen> createState() => _ReportBugScreenState();
}

class _ReportBugScreenState extends State<ReportBugScreen> {
  static const Color _bgTop = Color(0xFFF3F5FD);
  static const Color _bgBottom = Color(0xFFE9EDFA);
  static const Color _claySurface = Color(0xFFF8FAFF);
  static const Color _clayInner = Color(0xFFF0F3FB);
  static const Color _accent = Color(0xFF6C63FF);
  static const Color _accentSoft = Color(0xFFECE9FF);
  static const Color _textPrimary = Color(0xFF1A1F36);
  static const Color _textSecondary = Color(0xFF5E667A);
  static const Color _shadowDark = Color(0xFFD0D8EC);

  static const List<String> _categories = [
    'Expenses',
    'Tasks',
    'Rooms',
    'Chat',
    'Community',
    'Profile',
    'Other',
  ];

  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _stepsCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();

  final ImagePicker _picker = ImagePicker();
  final List<XFile> _attachments = [];
  String _selectedCategory = 'Other';
  bool _showOptional = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    _contactCtrl.text = user?.email ?? '';
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descriptionCtrl.dispose();
    _stepsCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  BoxDecoration _clayDecoration({
    Color color = _claySurface,
    double radius = 26,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.92),
        width: 1.5,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.white.withValues(alpha: 0.9),
          offset: const Offset(-5, -5),
          blurRadius: 14,
        ),
        BoxShadow(
          color: _shadowDark.withValues(alpha: 0.6),
          offset: const Offset(5, 6),
          blurRadius: 16,
        ),
      ],
    );
  }

  Future<void> _pickAttachment() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _claySurface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.photo_library_rounded,
                  color: _accent,
                ),
                title: const Text('Add Screenshot / Photo'),
                onTap: () => Navigator.pop(context, 'image'),
              ),
              ListTile(
                leading: const Icon(Icons.videocam_rounded, color: _accent),
                title: const Text('Add Screen Recording / Video'),
                onTap: () => Navigator.pop(context, 'video'),
              ),
            ],
          ),
        ),
      ),
    );

    if (choice == null) return;
    try {
      final XFile? picked;
      if (choice == 'image') {
        picked = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 80,
        );
      } else {
        picked = await _picker.pickVideo(
          source: ImageSource.gallery,
          maxDuration: const Duration(minutes: 2),
        );
      }
      if (picked != null && mounted) {
        setState(() => _attachments.add(picked!));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Attachment error: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid;
    final timestamp = DateTime.now().millisecondsSinceEpoch;

    try {
      final attachmentUrls = <Map<String, dynamic>>[];
      for (final file in _attachments) {
        final fileName = file.name;
        final ref = FirebaseStorage.instance.ref().child(
          'bug_reports/${uid ?? 'anonymous'}/$timestamp/$fileName',
        );

        final isVideo =
            (file.mimeType?.startsWith('video/') ?? false) ||
            fileName.toLowerCase().endsWith('.mp4');
        final bytes = isVideo
            ? await file.readAsBytes()
            : await ImageCompressor.compressXFileToMax2Mb(file);
        final metadata = SettableMetadata(
          contentType:
              file.mimeType ??
              (fileName.endsWith('.mp4') ? 'video/mp4' : 'image/jpeg'),
        );
        final uploadTask = await ref.putData(bytes, metadata);
        final url = await uploadTask.ref.getDownloadURL();
        attachmentUrls.add({
          'name': fileName,
          'url': url,
          'type':
              file.mimeType ??
              (file.path.endsWith('.mp4') ? 'video/mp4' : 'file'),
        });
      }

      await FirebaseFirestore.instance.collection('bug_reports').add({
        'category': _selectedCategory,
        'title': _titleCtrl.text.trim(),
        'description': _descriptionCtrl.text.trim(),
        'steps': _stepsCtrl.text.trim(),
        'contact': _contactCtrl.text.trim(),
        'userId': uid,
        'createdAt': FieldValue.serverTimestamp(),
        'attachments': attachmentUrls,
        'status': 'open',
        'appVersion': null,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bug report sent. Thank you!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not send report. Please try again.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_bgTop, _bgBottom],
          ),
        ),
        child: SafeArea(
          child: AbsorbPointer(
            absorbing: _submitting,
            child: Column(
              children: [
                // Compact light header
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 16, 4),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: _textPrimary,
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 4),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Report a Bug',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: _textPrimary,
                              ),
                            ),
                            Text(
                              'Quick & easy — takes 10 seconds',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: _textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Form(
                    key: _formKey,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
                      children: [
                        // Single horizontal row of area chips
                        SizedBox(
                          height: 38,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _categories.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final cat = _categories[index];
                              final selected = _selectedCategory == cat;
                              return ChoiceChip(
                                label: Text(cat),
                                selected: selected,
                                onSelected: (_) =>
                                    setState(() => _selectedCategory = cat),
                                selectedColor: _accent,
                                backgroundColor: _claySurface,
                                showCheckmark: false,
                                labelStyle: TextStyle(
                                  color: selected ? Colors.white : _textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                                side: BorderSide(
                                  color: selected
                                      ? _accent
                                      : Colors.white.withValues(alpha: 0.9),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Single clean clay form card
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: _clayDecoration(radius: 26),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _fieldLabel('What went wrong?'),
                              TextFormField(
                                controller: _titleCtrl,
                                style: const TextStyle(
                                  color: _textPrimary,
                                  fontSize: 14,
                                ),
                                decoration: _clayInputDecoration(
                                  hint: 'Short title (e.g. Split not saving)',
                                  prefixIcon: Icons.bug_report_outlined,
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty)
                                    ? 'Please enter a short title'
                                    : null,
                              ),
                              const SizedBox(height: 14),
                              _fieldLabel('Details'),
                              TextFormField(
                                controller: _descriptionCtrl,
                                maxLines: 3,
                                style: const TextStyle(
                                  color: _textPrimary,
                                  fontSize: 14,
                                ),
                                decoration: _clayInputDecoration(
                                  hint: 'Briefly describe the issue...',
                                  prefixIcon: Icons.notes_rounded,
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().length < 10)
                                    ? 'Please add at least 10 characters'
                                    : null,
                              ),
                              const SizedBox(height: 14),
                              // Compact inline attachments trigger + previews
                              Row(
                                children: [
                                  InkWell(
                                    onTap: _attachments.length >= 4
                                        ? null
                                        : _pickAttachment,
                                    borderRadius: BorderRadius.circular(14),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _accentSoft,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.attach_file_rounded,
                                            size: 17,
                                            color: _accent,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _attachments.isEmpty
                                                ? 'Attach Photo/Video'
                                                : 'Attachments (${_attachments.length}/4)',
                                            style: const TextStyle(
                                              color: _accent,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  TextButton(
                                    onPressed: () => setState(
                                      () => _showOptional = !_showOptional,
                                    ),
                                    style: TextButton.styleFrom(
                                      foregroundColor: _textSecondary,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    child: Text(
                                      _showOptional
                                          ? 'Hide optional'
                                          : '+ Steps / Contact',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_attachments.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: _attachments
                                      .asMap()
                                      .entries
                                      .map(
                                        (entry) => Stack(
                                          alignment: Alignment.topRight,
                                          children: [
                                            Container(
                                              width: 68,
                                              height: 68,
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                color: _clayInner,
                                              ),
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                child: _buildAttachmentPreview(
                                                  entry.value,
                                                ),
                                              ),
                                            ),
                                            InkWell(
                                              onTap: () => setState(
                                                () => _attachments.removeAt(
                                                  entry.key,
                                                ),
                                              ),
                                              child: Container(
                                                decoration: const BoxDecoration(
                                                  color: Colors.black54,
                                                  shape: BoxShape.circle,
                                                ),
                                                padding: const EdgeInsets.all(3),
                                                child: const Icon(
                                                  Icons.close_rounded,
                                                  size: 12,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                              if (_showOptional) ...[
                                const SizedBox(height: 14),
                                _fieldLabel('Steps to reproduce (optional)'),
                                TextFormField(
                                  controller: _stepsCtrl,
                                  maxLines: 2,
                                  style: const TextStyle(
                                    color: _textPrimary,
                                    fontSize: 14,
                                  ),
                                  decoration: _clayInputDecoration(
                                    hint: '1) Open... 2) Tap...',
                                    prefixIcon:
                                        Icons.format_list_numbered_rounded,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                _fieldLabel('Contact (email or phone)'),
                                TextFormField(
                                  controller: _contactCtrl,
                                  style: const TextStyle(
                                    color: _textPrimary,
                                    fontSize: 14,
                                  ),
                                  decoration: _clayInputDecoration(
                                    hint: 'We will reach out if needed',
                                    prefixIcon: Icons.alternate_email_rounded,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        // Gradient pill Send Report button
                        Container(
                          width: double.infinity,
                          height: 52,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF8378FF), Color(0xFF5A4FF3)],
                            ),
                            borderRadius: BorderRadius.circular(26),
                            boxShadow: [
                              BoxShadow(
                                color: _accent.withValues(alpha: 0.35),
                                offset: const Offset(0, 8),
                                blurRadius: 18,
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: _submitting ? null : _submit,
                              borderRadius: BorderRadius.circular(26),
                              child: Center(
                                child: _submitting
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.send_rounded,
                                            color: Colors.white,
                                            size: 18,
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            'Send Report',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: _accent,
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
      ),
    );
  }

  InputDecoration _clayInputDecoration({
    required String hint,
    required IconData prefixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintMaxLines: 2,
      errorMaxLines: 2,
      filled: true,
      fillColor: _clayInner,
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 8, right: 8),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _claySurface,
            borderRadius: BorderRadius.circular(11),
            boxShadow: [
              BoxShadow(
                color: _shadowDark.withValues(alpha: 0.45),
                offset: const Offset(2, 2),
                blurRadius: 5,
              ),
            ],
          ),
          child: Icon(prefixIcon, color: _accent, size: 18),
        ),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 50, minHeight: 38),
      hintStyle: const TextStyle(color: _textSecondary, fontSize: 13.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.95)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.95)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: _accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.3),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
    );
  }

  Widget _buildAttachmentPreview(XFile file) {
    final isVideo =
        file.mimeType?.startsWith('video') ?? file.path.endsWith('.mp4');
    if (isVideo) {
      return Container(
        color: Colors.black87,
        child: const Center(
          child: Icon(
            Icons.play_circle_fill_rounded,
            color: Colors.white,
            size: 28,
          ),
        ),
      );
    }

    if (kIsWeb) {
      return Image.network(
        file.path,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Center(child: Icon(Icons.broken_image_rounded)),
      );
    }

    return Image.file(
      File(file.path),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) =>
          const Center(child: Icon(Icons.broken_image_rounded)),
    );
  }
}
