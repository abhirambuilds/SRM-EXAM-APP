import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TeacherStudentResultDetailScreen extends StatefulWidget {
  final String examId;
  final String studentId;
  final String studentName;
  final String regNo;

  const TeacherStudentResultDetailScreen({
    super.key,
    required this.examId,
    required this.studentId,
    required this.studentName,
    required this.regNo,
  });

  @override
  State<TeacherStudentResultDetailScreen> createState() =>
      _TeacherStudentResultDetailScreenState();
}

class _TeacherStudentResultDetailScreenState
    extends State<TeacherStudentResultDetailScreen> {
  bool _loading = true;

  List<Map<String, dynamic>> _questions = [];

  final Map<String, List<int>> _selected = {};
  final Map<String, List<int>> _order = {};

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  // ================= LOAD DETAILS =================

  Future<void> _loadDetails() async {
    try {
      final client = Supabase.instance.client;

      // 1️⃣ Load submission
      final submission = await client
          .from('submissions')
          .select('answers')
          .eq('exam_id', widget.examId)
          .eq('student_id', widget.studentId)
          .maybeSingle();
      // If student never wrote the exam
if (submission == null) {
  if (!mounted) return;

  setState(() {
    _questions = [];
    _loading = false;
  });

  return;
}

// Student has submission
final Map<String, dynamic> raw =
    Map<String, dynamic>.from(submission['answers']);

for (final e in raw.entries) {
  _selected[e.key] = List<int>.from(e.value['selected']);
  _order[e.key] = List<int>.from(e.value['order']);
}


      // 2️⃣ Load questions
      final q = await client
          .from('questions')
          .select(
              'id, question_text, options, correct_answers, marks')
          .eq('exam_id', widget.examId)
          .order('order_index');

      if (!mounted) return;

      setState(() {
        _questions = List<Map<String, dynamic>>.from(q);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to load result details')),
      );
    }
  }

  // ================= HELPERS =================

  List<String> _rebuildOptions(List<String> original, List<int> order) {
    return order.map((i) => original[i]).toList();
  }

  List<int> _mapCorrect(List<int> correctOriginal, List<int> order) {
    final List<int> res = [];
    for (int i = 0; i < order.length; i++) {
      if (correctOriginal.contains(order[i])) {
        res.add(i);
      }
    }
    return res;
  }

  bool _isCorrect(List<int> sel, List<int> cor) {
    if (sel.length != cor.length) return false;
    return sel.toSet().difference(cor.toSet()).isEmpty;
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.studentName),
            Text(
              widget.regNo,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _questions.isEmpty
    ? const Center(
        child: Text(
          'Student did not attempt the exam',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      )
    : ListView.builder(

              padding: const EdgeInsets.all(16),
              itemCount: _questions.length,
              itemBuilder: (_, i) {
                final q = _questions[i];
                final qId = q['id'] as String;

                final originalOptions =
                    List<String>.from(q['options']);
                final correctOriginal =
                    List<int>.from(q['correct_answers']);

                final selected = _selected[qId]!;
                final order = _order[qId]!;

                final options =
                    _rebuildOptions(originalOptions, order);
                final correct =
                    _mapCorrect(correctOriginal, order);

                final ok = _isCorrect(selected, correct);

                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Q${i + 1}. ${q['question_text']}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ...List.generate(options.length, (j) {
                          final sel = selected.contains(j);
                          final cor = correct.contains(j);

                          return Container(
                            margin:
                                const EdgeInsets.only(bottom: 6),
                            decoration: BoxDecoration(
                              color: cor
                                  ? Colors.green.shade100
                                  : sel
                                      ? Colors.red.shade100
                                      : null,
                              borderRadius:
                                  BorderRadius.circular(8),
                            ),
                            child: ListTile(
                              title: Text(options[j]),
                              trailing: cor
                                  ? const Icon(Icons.check,
                                      color: Colors.green)
                                  : sel
                                      ? const Icon(Icons.close,
                                          color: Colors.red)
                                      : null,
                            ),
                          );
                        }),
                        const SizedBox(height: 8),
                        Text(
                          ok ? 'Marks: ${q['marks']}' : 'Marks: 0',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: ok ? Colors.green : Colors.red,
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
