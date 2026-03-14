import 'package:flutter/material.dart';

import '../student/student_dashboard_screen.dart';

class StudentSecurityNoticeScreen extends StatefulWidget {
  const StudentSecurityNoticeScreen({super.key});

  @override
  State<StudentSecurityNoticeScreen> createState() =>
      _StudentSecurityNoticeScreenState();
}

class _StudentSecurityNoticeScreenState
    extends State<StudentSecurityNoticeScreen> {

  // ================= CONSTANTS =================

  static const Color srmBlue = Color(0xFF1565C0);
  static const Color dangerRed = Color(0xFFD32F2F);

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async => false, // 🔒 back disabled
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Exam Security & Instructions'),
          centerTitle: true,
          backgroundColor: srmBlue,
        ),
        body: SafeArea(
          child: Column(
            children: [
              _securityBanner(),
              Expanded(child: _instructions()),
              _continueButton(),
            ],
          ),
        ),
      ),
    );
  }

  // ================= UI SECTIONS =================

  Widget _securityBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      color: dangerRed.withOpacity(0.1),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.security, color: dangerRed),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'This application is strictly monitored for examination security.',
              style: TextStyle(color: dangerRed, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _instructions() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          _SectionTitle('General Instructions'),
          _Bullet(
            'This application is provided exclusively for official examinations conducted by the institution.',
          ),
          _Bullet('You must use only one device to attend the exam.'),
          _Bullet('Ensure your internet connection is stable before starting.'),
          _Bullet('Keep your device charged or connected to power.'),

          SizedBox(height: 24),

          _SectionTitle('Rules During the Exam'),
          _Bullet('The app must remain open and visible throughout the exam.'),
          _Bullet(
            'Switching apps, opening recent apps, or leaving the app is monitored.',
          ),
          _Bullet(
            'Split screen, floating windows, chat heads, and overlays are not allowed.',
          ),
          _Bullet('Screenshots and screen recording are strictly prohibited.'),
          _Bullet('Do not attempt to minimize or background the app.'),

          SizedBox(height: 24),

          _SectionTitle('Important for iPhone Users'),
          _Bullet('iPhone system events may temporarily move the app to background.'),
          _Bullet('Incoming or outgoing phone calls may be treated as leaving the exam.'),
          _Bullet('Opening Control Center, Notification Center, or Siri may trigger a security warning.'),
          _Bullet('Face ID / Touch ID prompts and low battery alerts can also be detected as app switching.'),
          _Bullet('Repeated interruptions may automatically submit your exam.'),
          _Bullet('Before starting the exam, enable Do Not Disturb / Focus Mode and inform others not to call you.'),

          SizedBox(height: 24),

          _SectionTitle('Prohibited Activities'),
          _Bullet('Using another mobile phone, tablet, laptop, or smartwatch.'),
          _Bullet('Using assistants, screen sharing tools, or external help.'),
          _Bullet('Attempting to bypass or interfere with app security mechanisms.'),

          SizedBox(height: 24),

          _SectionTitle('Auto-Submission & Penalties'),
          _Bullet('Multiple security violations may result in automatic submission.'),
          _Bullet('Once submitted, answers cannot be changed.'),
          _Bullet('Faculty decisions regarding violations are final.'),

          SizedBox(height: 24),

          _SectionTitle('Final Declaration'),
          _Bullet('All activities are logged and auditable by faculty.'),
          _Bullet('By continuing, you agree to abide by all examination rules.'),

          SizedBox(height: 16),

          Text(
            'Failure to comply with these instructions may lead to disqualification.',
            style: TextStyle(fontWeight: FontWeight.w700, color: dangerRed),
          ),
        ],
      ),
    );
  }

  Widget _continueButton() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: srmBlue,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 6,
          ),
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => const StudentDashboardScreen(),
              ),
            );
          },
          child: const Text(
            'I UNDERSTAND & CONTINUE',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ),
      ),
    );
  }
}

// ================= UI HELPERS =================

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  final String text;
  const _Bullet(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ', style: TextStyle(fontSize: 18)),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 14.5, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
