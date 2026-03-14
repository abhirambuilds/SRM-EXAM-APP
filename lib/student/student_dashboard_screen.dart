import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../exam/exam_model.dart';
import 'student_exams_screen.dart';
import 'student_results_screen.dart';
import 'student_profile_screen.dart';
import '../auth/role_selection_screen.dart';

class StudentDashboardScreen extends StatefulWidget {
  const StudentDashboardScreen({super.key});

  @override
  State<StudentDashboardScreen> createState() =>
      _StudentDashboardScreenState();
}

class _StudentDashboardScreenState extends State<StudentDashboardScreen> {
  Timer? _refreshTimer;

  List<Exam> _exams = [];
  Set<String> _attemptedExamIds = {};

  bool _loading = true;
  bool _fetching = false;

  String _studentName = '';
  String _regNo = '';

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadExams();

    _refreshTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _loadExams(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  // ================= LOAD PROFILE =================

  Future<void> _loadProfile() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      final profile = await client
          .from('profiles')
          .select('name, reg_no')
          .eq('id', user.id)
          .single();

      if (!mounted) return;
      setState(() {
        _studentName = profile['name'] ?? '';
        _regNo = profile['reg_no'] ?? '';
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to load profile')),
      );
    }
  }

  // ================= LOAD EXAMS =================

  Future<void> _loadExams() async {
  if (_fetching) return;
  _fetching = true;

  try {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    final studentId = user.id;

    // 1️⃣ Get all class mappings (NORMAL + ELECTIVE)
    final mappings = await client
        .from('student_class_map')
        .select('class_id')
        .eq('student_id', studentId);

    if (mappings.isEmpty) {
      if (!mounted) return;
      setState(() {
        _exams = [];
        _attemptedExamIds = {};
        _loading = false;
      });
      return;
    }

    final classIds =
        mappings.map((m) => m['class_id'] as String).toList();

    // 2️⃣ submissions = attempted exams
    final submissions = await client
        .from('submissions')
        .select('exam_id')
        .eq('student_id', studentId);

    final attemptedIds = {
      for (final s in submissions) s['exam_id'] as String,
    };

    // 3️⃣ load ALL exams from ALL classes
    final examsRes = await client
        .from('exams')
        .select(
          'id, title, duration_minutes, start_time, is_stopped, is_deleted',
        )
        .inFilter('class_id', classIds)
        .eq('is_deleted', false)
        .order('start_time');

    final List<Exam> exams =
        examsRes.map<Exam>((row) => Exam.fromMap(row)).toList();

    if (!mounted) return;
    setState(() {
      _exams = exams;
      _attemptedExamIds = attemptedIds;
      _loading = false;
    });
  } catch (_) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Unable to load exams')),
    );
  } finally {
    _fetching = false;
  }
}

  // ================= LOGOUT =================

  Future<void> _confirmLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Do you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const RoleSelectionScreen()),
        (_) => false,
      );
    }
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        await _confirmLogout();
        return false;
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Student Dashboard'),
          automaticallyImplyLeading: false,
          actions: [
            IconButton(
              icon: const Icon(Icons.logout),
              onPressed: _confirmLogout,
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Welcome, $_studentName',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 20),

                  _dashboardCard(
                    icon: Icons.person,
                    title: 'Profile',
                    subtitle: _regNo,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentProfileScreen(),
                        ),
                      );
                    },
                  ),

                  _dashboardCard(
                    icon: Icons.assignment,
                    title: 'Exams',
                    subtitle: 'Write available exams',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentExamsScreen(),
                        ),
                      );
                    },
                  ),

                  _dashboardCard(
                    icon: Icons.bar_chart,
                    title: 'View Results',
                    subtitle: 'Check published results',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentResultsScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
      ),
    );
  }

  Widget _dashboardCard({
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: Icon(icon, size: 28),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
