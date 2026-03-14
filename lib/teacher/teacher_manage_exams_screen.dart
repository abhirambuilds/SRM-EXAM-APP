import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'teacher_edit_exam_screen.dart';

class TeacherManageExamsScreen extends StatefulWidget {
  const TeacherManageExamsScreen({super.key});

  @override
  State<TeacherManageExamsScreen> createState() =>
      _TeacherManageExamsScreenState();
}

class _TeacherManageExamsScreenState extends State<TeacherManageExamsScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _exams = [];

  @override
  void initState() {
    super.initState();
    _loadPendingExams();
  }

  // ================= LOAD PENDING (NOT STARTED) EXAMS =================
  // AUTHORITATIVE RULE:
  // • is_stopped = true  (exam not started yet)
  // • is_deleted = false
  // • teacher owns the exam

  Future<void> _loadPendingExams() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      final nowUtc = DateTime.now().toUtc().toIso8601String();

      final exams = await client
          .from('exams')
          .select('id, title, start_time')
          .eq('teacher_id', user.id)
          .eq('is_deleted', false)
          .eq('is_stopped', true)
          .gt('start_time', nowUtc) // 🔥 THIS IS THE FIX
          .order('start_time');

      if (!mounted) return;
      setState(() {
        _exams = List<Map<String, dynamic>>.from(exams);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to load exams: $e')));
    }
  }

  // ================= START EXAM NOW =================

  Future<void> _startExamNow(String examId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Start Exam Now'),
        content: const Text(
          'This will immediately start the exam for all students.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('START'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final nowUtc = DateTime.now().toUtc().toIso8601String();

    await Supabase.instance.client
        .from('exams')
        .update({
          'start_time': nowUtc, // authoritative
          'is_stopped': false, // exam is now LIVE
        })
        .eq('id', examId);

    _loadPendingExams();
  }

  // ================= DELETE EXAM =================

  Future<void> _deleteExam(String examId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Exam'),
        content: const Text(
          'This will permanently remove the exam.\n'
          'Only use this if the exam was created by mistake.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await Supabase.instance.client
        .from('exams')
        .update({'is_deleted': true, 'is_stopped': true})
        .eq('id', examId);

    _loadPendingExams();
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Exams')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _exams.isEmpty
          ? const Center(
              child: Text(
                'No exams to manage',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _exams.length,
              itemBuilder: (context, index) {
                final e = _exams[index];
                final start = DateTime.parse(e['start_time']).toLocal();

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    title: Text(
                      e['title'],
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Scheduled at '
                      '${start.day}/${start.month}/${start.year} '
                      '${start.hour.toString().padLeft(2, '0')}:'
                      '${start.minute.toString().padLeft(2, '0')}',
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'start') {
                          _startExamNow(e['id']);
                        } else if (value == 'edit') {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  TeacherEditExamScreen(examId: e['id']),
                            ),
                          ).then((_) => _loadPendingExams());
                        } else if (value == 'delete') {
                          _deleteExam(e['id']);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'start',
                          child: Text('Start Exam Now'),
                        ),
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'Delete',
                            style: TextStyle(color: Colors.red),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
