import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'teacher_live_monitor_screen.dart';

class TeacherLiveExamListScreen extends StatefulWidget {
  const TeacherLiveExamListScreen({super.key});

  @override
  State<TeacherLiveExamListScreen> createState() =>
      _TeacherLiveExamListScreenState();
}

class _TeacherLiveExamListScreenState extends State<TeacherLiveExamListScreen> {
  bool _loading = true;
  bool _endingExam = false;

  List<Map<String, dynamic>> _liveExams = [];
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadLiveExams();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _loadLiveExams(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  // ================= LOAD LIVE EXAMS (AUTHORITATIVE) =================
  // LIVE = started AND not stopped AND within duration

  Future<void> _loadLiveExams() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      final nowUtc = DateTime.now().toUtc();

      final exams = await client
          .from('exams')
          .select('id, title, class_id, start_time, duration_minutes')
          .eq('teacher_id', user.id)
          .eq('is_deleted', false)
          .eq('is_stopped', false)
          .lte('start_time', nowUtc.toIso8601String())
          .order('start_time');

      final List<Map<String, dynamic>> live = [];

      for (final e in exams) {
        final start = DateTime.parse(e['start_time']).toUtc();
        final duration = e['duration_minutes'] as int;
        final end = start.add(Duration(minutes: duration));

        if (nowUtc.isBefore(end)) {
          live.add(e);
        }
      }

      if (!mounted) return;
      setState(() {
        _liveExams = live;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to load live exams: $e')));
    }
  }

  // ================= END EXAM =================

  Future<void> _endExam(String examId) async {
    if (_endingExam) return;
    _endingExam = true;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('End Exam'),
        content: const Text(
          'This will immediately end the exam for ALL students.\n\n'
          '• All active students will be auto-submitted\n'
          '• This action cannot be undone',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('END EXAM'),
          ),
        ],
      ),
    );

    if (confirm != true) {
      _endingExam = false;
      return;
    }

    try {
      final client = Supabase.instance.client;

      await client.from('exams').update({'is_stopped': true}).eq('id', examId);

      await client.from('exam_sessions').delete().eq('exam_id', examId);

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Exam ended successfully')));

      _loadLiveExams();
    } finally {
      _endingExam = false;
    }
  }

  Future<void> _extendExamBy5Min(String examId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Extend Exam'),
        content: const Text(
          'This will extend the exam by 5 minutes for ALL students currently writing.\n\nContinue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Extend'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final client = Supabase.instance.client;

    // increment duration_minutes by 5
    await client.rpc(
      'extend_exam_duration',
      params: {'exam_id_input': examId, 'extra_minutes': 5},
    );

    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Exam extended by 5 minutes')));

    _loadLiveExams();
  }

  // ================= ACTION SHEET =================

  void _showActions(Map<String, dynamic> exam) {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.monitor, color: Colors.blue),
              title: const Text('Live Monitor'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TeacherLiveMonitorScreen(
                      examId: exam['id'],
                      examTitle: exam['title'],
                      classId: exam['class_id'],
                    ),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.stop_circle, color: Colors.red),
              title: const Text(
                'End Exam',
                style: TextStyle(color: Colors.red),
              ),
              onTap: () {
                Navigator.pop(context);
                _endExam(exam['id']);
              },
            ),
            ListTile(
              leading: const Icon(Icons.timer, color: Colors.orange),
              title: const Text('Extend 5 minutes'),
              onTap: () {
                Navigator.pop(context);
                _extendExamBy5Min(exam['id']);
              },
            ),
          ],
        ),
      ),
    );
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Live Exams')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _liveExams.isEmpty
          ? const Center(child: Text('No live exams running'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _liveExams.length,
              itemBuilder: (context, index) {
                final e = _liveExams[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.circle,
                      color: Colors.green,
                      size: 12,
                    ),
                    title: Text(e['title']),
                    subtitle: const Text('Exam is currently running'),
                    onTap: () => _showActions(e),
                  ),
                );
              },
            ),
    );
  }
}
