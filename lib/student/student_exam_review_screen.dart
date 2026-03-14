import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'image_viewer_screen.dart';

class StudentExamReviewScreen extends StatefulWidget {
  final String submissionId;

  const StudentExamReviewScreen({
    super.key,
    required this.submissionId,
  });

  @override
  State<StudentExamReviewScreen> createState() =>
      _StudentExamReviewScreenState();
}

class _StudentExamReviewScreenState
    extends State<StudentExamReviewScreen> {
  bool _loading = true;

  /// answers keyed by QUESTION ID (UUID)
  Map<String, dynamic> _answers = {};

  List<Map<String, dynamic>> _questions = [];

  @override
  void initState() {
    super.initState();
    _loadReview();
  }

  Future<void> _loadReview() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;

      if (user == null) {
        if (!mounted) return;
        Navigator.pop(context);
        return;
      }

      // 1️⃣ Load submission
      final submission = await client
          .from('submissions')
          .select('answers, exam_id')
          .eq('id', widget.submissionId)
          .maybeSingle();

      if (submission == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Review not available')),
        );
        Navigator.pop(context);
        return;
      }

      final String examId = submission['exam_id'];
      _answers = Map<String, dynamic>.from(submission['answers'] ?? {});

      // 2️⃣ Ensure results are published
      final exam = await client
          .from('exams')
          .select('results_published')
          .eq('id', examId)
          .maybeSingle();

      if (exam == null || exam['results_published'] != true) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Results not published yet')),
        );
        Navigator.pop(context);
        return;
      }

      // 3️⃣ Load questions
      final res = await client
          .from('questions')
          .select()
          .eq('exam_id', examId)
          .order('order_index');

      _questions = List<Map<String, dynamic>>.from(res);

      if (!mounted) return;
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to load exam review')),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Answer Review')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _questions.length,
              itemBuilder: (context, index) {
                final q = _questions[index];

                final String qId = q['id'] as String;
                final List<String> options =
                    List<String>.from(q['options'] ?? []);
                final Set<int> correct =
                    Set<int>.from(q['correct_answers'] ?? []);
                final Set<int> selected =
                    Set<int>.from(_answers[qId] ?? []);

                final bool isCorrect =
                    correct.length == selected.length &&
                    correct.difference(selected).isEmpty;

                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Q${index + 1}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),

                        if (q['question_text'] != null &&
                            q['question_text'].toString().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(q['question_text']),
                        ],

                        if (q['question_image'] != null) ...[
                          const SizedBox(height: 12),
                          GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ImageViewerScreen(
                                    imagePath: q['question_image'],
                                  ),
                                ),
                              );
                            },
                            child: Image.network(
                              q['question_image'],
                              height: 200,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ],

                        const SizedBox(height: 12),

                        ...List.generate(options.length, (i) {
                          final isCorrectOpt = correct.contains(i);
                          final isSelected = selected.contains(i);

                          Color color;
                          IconData icon;

                          if (isCorrectOpt && isSelected) {
                            color = Colors.green;
                            icon = Icons.check_circle;
                          } else if (isSelected && !isCorrectOpt) {
                            color = Colors.red;
                            icon = Icons.cancel;
                          } else if (isCorrectOpt) {
                            color = Colors.green;
                            icon = Icons.check_circle_outline;
                          } else {
                            color = Colors.grey;
                            icon = Icons.radio_button_unchecked;
                          }

                          return Padding(
                            padding:
                                const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(icon, color: color, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    options[i],
                                    style: TextStyle(color: color),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),

                        const SizedBox(height: 12),

                        Align(
                          alignment: Alignment.centerRight,
                          child: Chip(
                            label: Text(
                              isCorrect ? 'Correct' : 'Wrong',
                              style:
                                  const TextStyle(color: Colors.white),
                            ),
                            backgroundColor:
                                isCorrect ? Colors.green : Colors.red,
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
