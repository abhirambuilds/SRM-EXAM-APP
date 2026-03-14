import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'student_result_detail_screen.dart';

class StudentResultsScreen extends StatefulWidget {
  const StudentResultsScreen({super.key});

  @override
  State<StudentResultsScreen> createState() => _StudentResultsScreenState();
}

class _StudentResultsScreenState extends State<StudentResultsScreen> {
  bool _loading = true;
  bool _hasAnySubmission = false;

  String? _studentId;

  List<Map<String, dynamic>> _results = [];

  @override
  void initState() {
    super.initState();
    _loadResults();
  }

  // ================= LOAD RESULTS =================

  Future<void> _loadResults() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;

      if (user == null) {
        _safeFinish();
        return;
      }

      _studentId = user.id;

      final submissions = await client
          .from('submissions')
          .select(
            'exam_id, score, auto_submit_reason, submitted_at',
          )
          .eq('student_id', _studentId!)
          .order('submitted_at', ascending: false);

      if (submissions.isEmpty) {
        if (!mounted) return;
        setState(() {
          _results = [];
          _hasAnySubmission = false;
          _loading = false;
        });
        return;
      }

      _hasAnySubmission = true;

      // latest submission per exam (STRICT newest)
final Map<String, Map<String, dynamic>> latestByExam = {};

for (final s in submissions) {
  final examId = s['exam_id'] as String;

  if (!latestByExam.containsKey(examId)) {
    latestByExam[examId] = s;
    continue;
  }

  final existing = latestByExam[examId]!;
  final oldTime = DateTime.parse(existing['submitted_at']);
  final newTime = DateTime.parse(s['submitted_at']);

  if (newTime.isAfter(oldTime)) {
    latestByExam[examId] = s;
  }
}

      final examIds = latestByExam.keys.toList();
      if (examIds.isEmpty) {
        _safeFinish();
        return;
      }

      final exams = await client
          .from('exams')
          .select('id, title, results_published')
          .inFilter('id', examIds);

      final examMap = {for (final e in exams) e['id']: e};

      final List<Map<String, dynamic>> finalResults = [];

      for (final entry in latestByExam.entries) {
        final exam = examMap[entry.key];
        if (exam == null) continue;
        if (exam['results_published'] != true) continue;

        final s = entry.value;

        finalResults.add({
          'exam_id': entry.key,
          'title': exam['title'] ?? 'Exam',
          'score': s['score'] ?? 0,
          'reason': s['auto_submit_reason'] ?? 'normal',
          'submitted_at': s['submitted_at'],
        });
      }

      finalResults.sort(
        (a, b) => DateTime.parse(b['submitted_at'])
            .compareTo(DateTime.parse(a['submitted_at'])),
      );

      if (!mounted) return;
      setState(() {
        _results = finalResults;
        _loading = false;
      });
    } catch (_) {
      _safeFinish();
    }
  }

  void _safeFinish() {
    if (!mounted) return;
    setState(() {
      _results = [];
      _loading = false;
    });
  }

  // ================= HELPERS =================

  String _formatReason(String r) {
    switch (r) {
      case 'malpractice':
        return 'Malpractice';
      case 'network_lost':
        return 'Network Issue';
      case 'time_over':
        return 'Time Over';
      case 'teacher_stop':
        return 'Stopped by Teacher';
      case 'blocked':
        return 'Blocked';
      default:
        return 'Normal';
    }
  }

  Color _reasonColor(String r) {
    switch (r) {
      case 'normal':
        return Colors.green;
      case 'time_over':
        return Colors.orange;
      case 'network_lost':
        return Colors.deepOrange;
      default:
        return Colors.red;
    }
  }

  IconData _reasonIcon(String r) {
    if (r == 'normal') return Icons.check_circle;
    if (r == 'time_over') return Icons.timer_off;
    if (r == 'network_lost') return Icons.wifi_off;
    return Icons.warning;
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Results')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _results.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.assignment_outlined,
                        size: 64,
                        color: Colors.grey,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _hasAnySubmission
                            ? 'Results not published yet'
                            : 'You have not attempted any exams',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadResults,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _results.length,
                    itemBuilder: (context, index) {
                      final r = _results[index];
                      final reason = r['reason'];

                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          if (_studentId == null) return;

                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => StudentResultDetailScreen(
                                examId: r['exam_id'],
                                examTitle: r['title'],
                                studentId: _studentId!,
                              ),
                            ),
                          );
                        },
                        child: Card(
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          margin: const EdgeInsets.only(bottom: 14),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Icon(
                                  _reasonIcon(reason),
                                  color: _reasonColor(reason),
                                  size: 32,
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        r['title'],
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Score: ${r['score']}',
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Submission: ${_formatReason(reason)}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: _reasonColor(reason),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
