import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../exam/exam_model.dart';
import 'student_exam_screen.dart';

class StudentExamsScreen extends StatefulWidget {
  const StudentExamsScreen({super.key});

  @override
  State<StudentExamsScreen> createState() => _StudentExamsScreenState();
}

class _StudentExamsScreenState extends State<StudentExamsScreen> {
  bool _loading = true;
  bool _fetching = false;
  Set<String> _runningSessions = {};

  List<Exam> _exams = [];
  Set<String> _attemptedExamIds = {};

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadData();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _loadData(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  // ================= LOAD DATA =================

  Future<void> _loadData() async {
  if (_fetching) return;
  _fetching = true;

  try {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    // 1️⃣ Get all class mappings of the student
    final mappings = await client
        .from('student_class_map')
        .select('class_id')
        .eq('student_id', user.id);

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

    // 2️⃣ Fetch exams for ALL those classes
    final examRows = await client
        .from('exams')
        .select()
        .inFilter('class_id', classIds)
        .eq('is_deleted', false)
        .order('start_time');

    final exams = examRows.map((e) => Exam.fromMap(e)).toList();

    // 3️⃣ Fetch submissions
    final submissions = await client
        .from('submissions')
        .select('exam_id')
        .eq('student_id', user.id);
        // 4️⃣ Fetch active sessions (student entered but not submitted)
final sessions = await client
    .from('exam_sessions')
    .select('exam_id')
    .eq('student_id', user.id);

final attemptedIds = {
  ...submissions.map((s) => s['exam_id'] as String),
};

final sessionExamIds = {
  ...sessions.map((s) => s['exam_id'] as String),
};


    if (!mounted) return;
    setState(() {
      _exams = exams;
      _attemptedExamIds = attemptedIds;
_runningSessions = sessionExamIds;

      _loading = false;
    });
  } catch (_) {
    if (!mounted) return;
    setState(() => _loading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Failed to load exams')),
    );
  } finally {
    _fetching = false;
  }
}


  Future<bool> _isBlocked(String examId, String studentId) async {
    final client = Supabase.instance.client;

    final block = await client
        .from('exam_blocks')
        .select('student_id')
        .eq('exam_id', examId)
        .eq('student_id', studentId)
        .maybeSingle();

    return block != null;
  }

  // ================= STATUS =================

  String _statusText(Exam exam, bool attempted) {

  // 🔥 student has active exam session (rejoin case)
  if (_runningSessions.contains(exam.id)) {
    return 'Resume Exam';
  }

  // real submission
  if (attempted) return 'Submitted';


    final now = DateTime.now().toUtc();;

    if (now.isBefore(exam.startTime)) {
      return 'Not Started';
    }

    switch (exam.status) {
      case ExamStatus.running:
        return 'Running';
      case ExamStatus.ended:
        return 'Ended';
      case ExamStatus.notStarted:
        return 'Not Started';
    }
  }

 Color _statusColor(Exam exam, bool attempted) {

  // 🔥 active running session
  if (_runningSessions.contains(exam.id)) {
    return Colors.orange;
  }

  if (attempted) return Colors.blue;


    final now = DateTime.now().toUtc();

    if (now.isBefore(exam.startTime)) {
      return Colors.grey;
    }

    switch (exam.status) {
      case ExamStatus.running:
        return Colors.green;
      case ExamStatus.ended:
        return Colors.red;
      case ExamStatus.notStarted:
        return Colors.grey;
    }
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Available Exams')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _exams.isEmpty
          ? const Center(child: Text('No exams available'))
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _exams.length,
                itemBuilder: (context, index) {
                  final exam = _exams[index];
                  final attempted = _attemptedExamIds.contains(exam.id);

                  final canWrite =
    exam.status == ExamStatus.running &&
    (!attempted || _runningSessions.contains(exam.id));


                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      title: Text(
                        exam.title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('Duration: ${exam.durationMinutes} mins'),
                      trailing: Chip(
                        label: Text(
                          _statusText(exam, attempted),
                          style: const TextStyle(color: Colors.white),
                        ),
                        backgroundColor: _statusColor(exam, attempted),
                      ),
                      enabled: canWrite,
                      onTap: canWrite
                          ? () async {
                              final client = Supabase.instance.client;
                              final user = client.auth.currentUser;
                              if (user == null) return;

                              final blocked = await _isBlocked(
                                exam.id,
                                user.id,
                              );

                              if (blocked) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'You are blocked from this exam',
                                    ),
                                  ),
                                );
                                return;
                              }

                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => StudentExamScreen(exam: exam),
                                ),
                              );
                            }
                          : null,
                    ),
                  );
                },
              ),
            ),
    );
  }
}
