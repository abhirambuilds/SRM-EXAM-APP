import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StudentResultDetailScreen extends StatefulWidget {
  final String examId;
  final String examTitle;
  final String studentId;

  const StudentResultDetailScreen({
    super.key,
    required this.examId,
    required this.examTitle,
    required this.studentId,
  });

  @override
  State<StudentResultDetailScreen> createState() =>
      _StudentResultDetailScreenState();
}

class _StudentResultDetailScreenState
    extends State<StudentResultDetailScreen> {
  bool _loading = true;

  List<Map<String, dynamic>> _questions = [];

  final Map<String, List<int>> _selected = {};
  final Map<String, List<int>> _order = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final client = Supabase.instance.client;

      final submission = await client
    .from('submissions')
    .select('answers, submitted_at')
    .eq('exam_id', widget.examId)
    .eq('student_id', widget.studentId)
    .order('submitted_at', ascending: false)
    .limit(1)
    .maybeSingle();

if (submission == null) {
  throw Exception('No submission found');
}


      final Map<String, dynamic> raw =
          Map<String, dynamic>.from(submission['answers']);

      for (final e in raw.entries) {
        _selected[e.key] = List<int>.from(e.value['selected']);
        _order[e.key] = List<int>.from(e.value['order']);
      }

      final q = await client
          .from('questions')
          .select(
              'id, question_text, options, correct_answers, marks')
          .eq('exam_id', widget.examId)
          .order('order_index');

      setState(() {
        _questions = List<Map<String, dynamic>>.from(q);
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to load result details')),
      );
    }
  }

  List<String> _rebuildOptions(
      List<String> original, List<int> order) {
    return order.map((i) => original[i]).toList();
  }

  List<int> _mapCorrect(
      List<int> correctOriginal, List<int> order) {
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.examTitle)),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _questions.length,
        itemBuilder: (_, i) {
          final q = _questions[i];
          final qId = q['id'] as String;

          final originalOptions =
              List<String>.from(q['options']);
          final correctOriginal =
              List<int>.from(q['correct_answers']);

       final order = _order[qId] ?? [];
final selected = _selected[qId] ?? [];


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
                      margin: const EdgeInsets.only(bottom: 6),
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
                      color:
                          ok ? Colors.green : Colors.red,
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
