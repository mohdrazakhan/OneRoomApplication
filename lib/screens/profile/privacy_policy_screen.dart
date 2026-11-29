// lib/screens/profile/privacy_policy_screen.dart
import 'package:flutter/material.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _buildSection(
            title: 'Introduction',
            content:
                'This Privacy Policy ("Policy") describes how OneRoom, a product and part of its parent company Urban Blend ("we", "our", or "us"), collects, uses, stores, processes, and discloses personal information when you access or use the OneRoom mobile application and related services (collectively, the "Service"). By accessing or using the Service, you acknowledge that you have read, understood, and agreed to the practices described in this Policy.',
          ),
          _buildSection(
            title: '1. Information We Collect',
            content:
                'We collect only the information reasonably necessary to operate, secure, and improve the Service:\n\n'
                '• Account & Identity Data: Display name, email address, phone number, profile photograph, tagline, date of birth, authentication provider identifiers (Email/Password, Google Sign-In, Apple Sign-In, or Phone Authentication), and subscription tier status.\n'
                '• Room & Collaboration Data: Room names, room photographs, 6-character join codes, member lists, guest participant entries, custom expense categories, and room audit logs.\n'
                '• Financial, Expense & Personal Wallet Data: Shared room expenses, split calculations, payment and settlement records, receipt images, Personal Wallet expenses, fixed/recurring bills, and Udhaar (lending/borrowing) records including optional counterparty names, photos, and receipts.\n'
                '• Task & Scheduling Data: Task titles, categories, rotation schedules, assignments, completion status, and task swap requests.\n'
                '• Communication & Media Data: Room chat messages, voice recordings, images, videos, polls, and read-receipt timestamps.\n'
                '• One Community & Flea Market Data: Community display name, avatar, permanently selected gender (which cannot be changed once set), optional city and bio, Ghost Mode alias settings, public lounge messages, Flea Market item listings and photos, friend requests, private 1-on-1 direct messages, moderation block records, and appeal submissions. Your email address and phone number are never published in your public community profile.\n'
                '• Device, Telemetry & Advertising Data: Device model, operating system version, app version, Firebase Cloud Messaging (FCM) push tokens, Firebase Analytics usage events, Firebase App Check attestation signals, and advertising identifiers processed by Google Mobile Ads.',
          ),
          _buildSection(
            title: '2. Device Permissions We Request',
            content:
                'Depending on the features you choose to use, OneRoom may request access to:\n\n'
                '• Camera: To scan room QR codes and capture profile, receipt, or Flea Market photos.\n'
                '• Microphone: To record and send voice messages in chat.\n'
                '• Photos, Media & Files: To upload profile images, expense receipts, chat attachments, and market item photos, and to export PDF or Excel reports.\n'
                '• Contacts: To optionally select contacts when recording personal Udhaar transactions.\n'
                '• Notifications: To deliver task reminders, expense updates, chat alerts, and community messages.',
          ),
          _buildSection(
            title: '3. How We Use Your Information',
            content:
                'We process your information for legitimate operational and contractual purposes, including to:\n\n'
                '• Authenticate your account, synchronize room data in real time, and maintain your preferences.\n'
                '• Calculate shared balances, record settlements, generate PDF/Excel summaries, and manage rotating roommate tasks.\n'
                '• Facilitate room chat, One Community lounge participation, Flea Market listings, and direct messaging.\n'
                '• Enforce community safety, role-based moderation, block/appeal workflows, and fraud/abuse prevention.\n'
                '• Deliver transactional push notifications, in-app announcements, and Remote Config feature updates.\n'
                '• Display advertisements (where applicable) and monitor application stability and performance.',
          ),
          _buildSection(
            title: '4. Local Storage & Offline Persistence',
            content:
                'To provide fast startup and offline availability, OneRoom stores a local copy of your active session data on your device using SharedPreferences (including your user profile, room list, room order, cached balances, member display profiles, recent expenses, and recent chat messages) as well as Cloud Firestore local SQLite persistence (capped at 40 MB). Local session caches are cleared when you sign out of the application.',
          ),
          _buildSection(
            title: '5. Cloud Storage, Security & Third-Party Processors',
            content:
                'Your cloud data is stored and processed using Google Firebase services (Firebase Authentication, Cloud Firestore, Cloud Storage, Cloud Functions, Cloud Messaging, Firebase Analytics, Firebase In-App Messaging, Firebase Remote Config, and Firebase App Check), protected by transport encryption (HTTPS/TLS) and server-side security rules.\n\n'
                'For users on ad-supported tiers, banner advertisements are served by Google Mobile Ads (AdMob), which may collect device identifiers and ad interaction metrics in accordance with Google\'s Privacy Policy.',
          ),
          _buildSection(
            title: '6. Data Sharing & Disclosure',
            content:
                'We do not sell or rent your personal information. We disclose information only in the following circumstances:\n\n'
                '• Room Members: Expense, task, settlement, and chat data within a room are visible to other members of that same room.\n'
                '• One Community Users: Messages, market listings, and community profile fields you choose to share are visible to opted-in community participants (or under your Ghost Mode alias when enabled).\n'
                '• Service Providers: Trusted infrastructure partners (such as Google Firebase and Google AdMob) processing data strictly to operate the Service.\n'
                '• Legal Compliance & Safety: When required by applicable law, legal process, or to protect the rights, safety, and integrity of OneRoom and its users.',
          ),
          _buildSection(
            title: '7. Notifications & Communication Preferences',
            content:
                'You may manage or disable notifications at any time in Profile > Notifications (including Push Notifications, Task Reminders, Expense Reminders, Chat Notifications, and Expense/Payment Alerts) or through your device\'s operating system settings.',
          ),
          _buildSection(
            title: '8. Data Retention & Your Rights',
            content:
                'We retain your information for as long as your account remains active or as needed to provide the Service. Subject to applicable law, you have the right to:\n\n'
                '• Access and update your profile details directly within the application.\n'
                '• Export your expense and personal records in PDF or Excel format.\n'
                '• Leave rooms, opt out of One Community, or enable Ghost Mode.\n'
                '• Request deletion of your account and associated personal data by contacting us at care.oneroom@gmail.com or support@oneroom.living.',
          ),
          _buildSection(
            title: '9. Children\'s Privacy',
            content:
                'OneRoom is not directed to individuals under the age of 13 (or the minimum age of digital consent in your jurisdiction). We do not knowingly collect personal data from children. If you believe a child has provided personal data to us, please contact us so we may promptly delete it.',
          ),
          _buildSection(
            title: '10. Changes to This Privacy Policy',
            content:
                'We may revise this Policy periodically to reflect updates to the Service or applicable law. Material changes will be reflected by updating the "Last Updated" date below and, where appropriate, via in-app notice. Continued use of the Service after any update constitutes acceptance of the revised Policy.',
          ),
          _buildSection(
            title: '11. Contact Information',
            content:
                'If you have any questions, requests, or concerns regarding this Privacy Policy or our data practices, please contact us at:\n\n'
                'Email: care.oneroom@gmail.com / support@oneroom.living\n'
                'Phone: +91 7906944241\n'
                'Website: https://www.oneroom.living/',
          ),
          const SizedBox(height: 20),
          Center(
            child: Text(
              'Last Updated: November 28, 2026',
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildSection({required String title, required String content}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.deepPurple,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            content,
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[800],
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}
