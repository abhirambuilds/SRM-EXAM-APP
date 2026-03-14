import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../exam/exam_model.dart';
import '../auth/role_selection_screen.dart';
import 'teacher_class_map_screen.dart';
import 'teacher_mapped_classes_screen.dart';
import 'create_exam_screen.dart';
import 'teacher_manage_exams_screen.dart';
import 'teacher_live_exam_list_screen.dart';
import 'teacher_results_screen.dart';
import 'teacher_profile_screen.dart';

class TeacherDashboardScreen extends StatefulWidget {
  const TeacherDashboardScreen({super.key});

  @override
  State<TeacherDashboardScreen> createState() =>
      _TeacherDashboardScreenState();
}

class _TeacherDashboardScreenState extends State<TeacherDashboardScreen> {
  bool _loading = true;
  bool _hasMappedClasses = false;

  String _teacherName = 'Teacher';

  @override
  void initState() {
    super.initState();
    _loadTeacherName();
    _checkMappedClasses();
  }

  // ================= LOAD TEACHER NAME =================

  Future<void> _loadTeacherName() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      final profile = await client
          .from('profiles')
          .select('name')
          .eq('id', user.id)
          .single();

      if (!mounted) return;
      setState(() {
        _teacherName = profile['name'] ?? 'Teacher';
      });
    } catch (_) {}
  }

  // ================= CHECK MAPPED CLASSES =================

  Future<void> _checkMappedClasses() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    final res = await client
        .from('teacher_class_map')
        .select('id')
        .eq('teacher_id', user.id);

    if (!mounted) return;

    setState(() {
      _hasMappedClasses = res.isNotEmpty;
      _loading = false;
    });
  }

  // ================= CREATE EXAM FLOW =================

  Future<void> _openCreateExam() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    final mapRes = await client
        .from('teacher_class_map')
        .select('class_id')
        .eq('teacher_id', user.id);

    if (mapRes.isEmpty) {
      _requireMapping();
      return;
    }

    final classIds = mapRes.map((e) => e['class_id'] as String).toList();

    final classes = await client
        .from('classes')
        .select('id, name, section, department, year')
        .inFilter('id', classIds)
        .order('name');

    if (!mounted) return;

    // 🔑 IMPORTANT FIX: Expect Exam, NOT Map
    final Exam? createdExam = await Navigator.push<Exam>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CreateExamScreen(classes: List<Map<String, dynamic>>.from(classes)),
      ),
    );

    if (createdExam == null) return;
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Exam created successfully')),
    );
  }

  // ================= LOGOUT =================

  void _logout() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Do you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(
                  builder: (_) => const RoleSelectionScreen(),
                ),
                (_) => false,
              );
            },
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }

  void _requireMapping() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Please map at least one class first')),
    );
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async => false,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Teacher Dashboard'),
          automaticallyImplyLeading: false,
          actions: [
            IconButton(
              icon: const Icon(Icons.logout),
              onPressed: _logout,
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding: const EdgeInsets.all(16),
                child: ListView(
                  children: [
                    Text(
                      'Welcome, $_teacherName',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 24),

                    _card(
                      icon: Icons.person,
                      title: 'My Profile',
                      subtitle: 'View your profile and change password',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TeacherProfileScreen(),
                        ),
                      ),
                    ),

                    _card(
                      icon: Icons.link,
                      title: 'Map Classes',
                      subtitle: 'Assign yourself to classes you teach',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TeacherClassMapScreen(),
                        ),
                      ).then((_) => _checkMappedClasses()),
                    ),

                    _card(
                      icon: Icons.groups,
                      title: 'My Classes',
                      subtitle: 'View students in your classes',
                      enabled: _hasMappedClasses,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TeacherMappedClassesScreen(),
                        ),
                      ),
                    ),

                    _card(
                      icon: Icons.add_box,
                      title: 'Create Exam',
                      subtitle: 'Create a new exam',
                      enabled: _hasMappedClasses,
                      onTap: _openCreateExam,
                    ),

                    _card(
                      icon: Icons.edit,
                      title: 'Manage Exams',
                      subtitle: 'Start, edit or delete exams',
                      enabled: _hasMappedClasses,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              const TeacherManageExamsScreen(),
                        ),
                      ),
                    ),

                    _card(
                      icon: Icons.wifi_tethering,
                      title: 'Live Exams',
                      subtitle: 'Monitor running exams',
                      enabled: _hasMappedClasses,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              const TeacherLiveExamListScreen(),
                        ),
                      ),
                    ),

                    _card(
                      icon: Icons.bar_chart,
                      title: 'Results',
                      subtitle: 'View and publish results',
                      enabled: _hasMappedClasses,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              const TeacherResultsScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _card({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool enabled = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          enabled: enabled,
          onTap: enabled ? onTap : _requireMapping,
        ),
      ),
    );
  }
}
