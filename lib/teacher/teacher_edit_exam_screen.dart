import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../exam/question_model.dart';
import 'add_question_screen.dart';

class TeacherEditExamScreen extends StatefulWidget {
  final String examId;

  const TeacherEditExamScreen({super.key, required this.examId});

  @override
  State<TeacherEditExamScreen> createState() =>
      _TeacherEditExamScreenState();
}

class _TeacherEditExamScreenState extends State<TeacherEditExamScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _alreadyStarted = false;

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _durationController = TextEditingController();

  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;

  List<Map<String, dynamic>> _questions = [];

  // ================= INIT =================

  @override
  void initState() {
    super.initState();
    _loadExam();
  }

  // ================= LOAD EXAM =================

  Future<void> _loadExam() async {
    try {
      final client = Supabase.instance.client;

      final exam = await client
          .from('exams')
          .select('title, duration_minutes, start_time')
          .eq('id', widget.examId)
          .single();

      final startUtc = DateTime.parse(exam['start_time']).toUtc();
      final startLocal = startUtc.toLocal();

      _alreadyStarted = startUtc.isBefore(DateTime.now().toUtc());

      _titleController.text = exam['title'];
      _durationController.text =
          exam['duration_minutes'].toString();

      _selectedDate = DateTime(
        startLocal.year,
        startLocal.month,
        startLocal.day,
      );

      _selectedTime = TimeOfDay(
        hour: startLocal.hour,
        minute: startLocal.minute,
      );

      await _loadQuestions();

      if (mounted) setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to load exam')),
      );
      Navigator.pop(context);
    }
  }

  Future<void> _loadQuestions() async {
    final res = await Supabase.instance.client
        .from('questions')
        .select()
        .eq('exam_id', widget.examId)
        .order('order_index');

    _questions = List<Map<String, dynamic>>.from(res);
  }

  // ================= SAVE EXAM =================

  Future<void> _saveExam() async {
    if (_alreadyStarted) {
      _error('Exam already started');
      return;
    }

    if (_titleController.text.trim().isEmpty ||
        _durationController.text.trim().isEmpty ||
        _selectedDate == null ||
        _selectedTime == null) {
      _error('Fill all fields');
      return;
    }

    final localStart = DateTime(
      _selectedDate!.year,
      _selectedDate!.month,
      _selectedDate!.day,
      _selectedTime!.hour,
      _selectedTime!.minute,
    );

    setState(() => _saving = true);

    try {
      await Supabase.instance.client.from('exams').update({
        'title': _titleController.text.trim(),
        'duration_minutes': int.parse(_durationController.text),
        'start_time': localStart.toUtc().toIso8601String(),
      }).eq('id', widget.examId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Exam updated')),
        );
      }
    } catch (_) {
      _error('Failed to update exam');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ================= EDIT QUESTION =================

  Future<void> _editQuestion(Map<String, dynamic> q) async {
    if (_alreadyStarted) return;
    final options = List<String>.from(q['options']);
    final question = Question(
      id: q['id'],
      examId: widget.examId,
      text: q['question_text'],
      imagePath: q['question_image'],
      options: List<String>.from(q['options']),
      correctAnswers: List<int>.from(q['correct_answers']),
      marks: q['marks'],
      type: q['question_type'] == 'single'
          ? QuestionType.single
          : QuestionType.multi,
      optionOrder: List.generate(options.length, (i) => i),    
    );

    final updated = await Navigator.push<Question>(
      context,
      MaterialPageRoute(
        builder: (_) => AddQuestionScreen(
          existingQuestion: question,
        ),
      ),
    );

    if (updated == null) return;

    /// 🔒 CRITICAL FIX
    final String? imageToSave =
        (updated.imagePath == null ||
                updated.imagePath!.trim().isEmpty)
            ? null
            : updated.imagePath;

    final String? textToSave =
        (updated.text == null ||
                updated.text!.trim().isEmpty)
            ? null
            : updated.text!.trim();

    await Supabase.instance.client.from('questions').update({
      'question_text': textToSave,
      'question_image': imageToSave,
      'options': updated.options,
      'correct_answers': updated.correctAnswers,
      'marks': updated.marks,
      'question_type':
          updated.type == QuestionType.single ? 'single' : 'multi',
    }).eq('id', q['id']);

    await _loadQuestions();
    if (mounted) setState(() {});
  }

  // ================= DELETE QUESTION =================

  Future<void> _deleteQuestion(String id) async {
    if (_alreadyStarted) return;

    await Supabase.instance.client
        .from('questions')
        .delete()
        .eq('id', id);

    await _loadQuestions();
    if (mounted) setState(() {});
  }

  // ================= DELETE EXAM =================

  Future<void> _deleteExam() async {
    if (_alreadyStarted) {
      _error('Cannot delete started exam');
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Exam'),
        content: const Text(
          'This will permanently delete the exam and all related data.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Colors.red,
            ),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final client = Supabase.instance.client;

    await client.from('submissions').delete().eq('exam_id', widget.examId);
    await client.from('exam_sessions').delete().eq('exam_id', widget.examId);
    await client.from('questions').delete().eq('exam_id', widget.examId);
    await client.from('exams').delete().eq('id', widget.examId);

    if (!mounted) return;
    Navigator.pop(context, true);
  }

  // ================= HELPERS =================

  void _error(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Exam'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: _deleteExam,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _titleController,
                  decoration:
                      const InputDecoration(labelText: 'Exam Title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _durationController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Duration (minutes)',
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _saving ? null : _saveExam,
                  child: const Text('SAVE EXAM'),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Questions',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                ..._questions.map((q) {
                  final hasText =
                      q['question_text'] != null &&
                          q['question_text']
                              .toString()
                              .trim()
                              .isNotEmpty;

                  return Card(
                    child: ListTile(
                      title: Text(
                        hasText
                            ? q['question_text']
                            : 'Image Question',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit),
                            onPressed: () => _editQuestion(q),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete,
                              color: Colors.red,
                            ),
                            onPressed: () =>
                                _deleteQuestion(q['id']),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
    );
  }
}
