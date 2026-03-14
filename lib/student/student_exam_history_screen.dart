import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'student_exam_review_screen.dart';

class StudentExamHistoryScreen extends StatefulWidget {
  const StudentExamHistoryScreen({super.key});

  @override
  State<StudentExamHistoryScreen> createState() =>
      _StudentExamHistoryScreenState();
}

class _StudentExamHistoryScreenState extends State<StudentExamHistoryScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _submissions = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;

      if (user == null) {
        if (!mounted) return;
        setState(() => _loading = false);
        return;
      }

      final res = await client
          .from('submissions')
          .select('id, score, submitted_at, exams(title, results_published)')
          .eq('student_id', user.id)
          .order('submitted_at', ascending: false);

      if (!mounted) return;

      setState(() {
        _submissions = List<Map<String, dynamic>>.from(res);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to load exam history'),
        ),
      );
    }
  }

  String _formatDate(DateTime dt) {
    final d = dt.toLocal();
    return '${d.day}/${d.month}/${d.year} '
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exam History')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _submissions.isEmpty
              ? const Center(
                  child: Text(
                    'No completed exams yet',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _submissions.length,
                  itemBuilder: (context, index) {
                    final sub = _submissions[index];
                    final exam = sub['exams'];
                    final examTitle = exam?['title'] ?? 'Exam';
                    final submittedAt =
                        DateTime.parse(sub['submitted_at']);
                    final score = sub['score'];
                    final published =
                        exam != null && exam['results_published'] == true;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        title: Text(
                          examTitle,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Submitted on ${_formatDate(submittedAt)}',
                        ),
                        trailing: Chip(
                          label: Text(
                            published
                                ? 'Score: $score'
                                : 'Result not published',
                            style: const TextStyle(color: Colors.white),
                          ),
                          backgroundColor:
                              published ? Colors.green : Colors.grey,
                        ),
                        onTap: published
                            ? () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        StudentExamReviewScreen(
                                          submissionId: sub['id'],
                                        ),
                                  ),
                                );
                              }
                            : null,
                      ),
                    );
                  },
                ),
    );
  }
}
