// create_exam_screen.dart
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:convert';
import 'package:excel/excel.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'excel_template_preview_screen.dart';
import '../exam/exam_model.dart';
import '../exam/question_model.dart';
import 'add_question_screen.dart';

class CreateExamScreen extends StatefulWidget {
  final List<Map<String, dynamic>> classes;

  const CreateExamScreen({super.key, required this.classes});

  @override
  State<CreateExamScreen> createState() => _CreateExamScreenState();
}

class _CreateExamScreenState extends State<CreateExamScreen> {
  final TextEditingController titleController = TextEditingController();
  final TextEditingController durationController = TextEditingController();

  Map<String, dynamic>? _selectedClass;

  DateTime? selectedDate;
  TimeOfDay? selectedTime;
  int? _selectedYear;
  List<Map<String, dynamic>> _filteredClasses = [];

  final List<Question> _questions = [];

  // 🔥 Camera monitoring toggle (ONLY ONE)
  bool _enableCameraMonitoring = false;

  bool _processingUpload = false;
  bool _saving = false;

  // ================= PICK DATE =================
  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (date != null && mounted) {
      setState(() => selectedDate = date);
    }
  }

  // ================= PICK TIME =================
  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: selectedTime ?? TimeOfDay.now(),
    );

    if (time != null && mounted) {
      setState(() => selectedTime = time);
    }
  }

  // ================= ADD QUESTION (manual) =================
  Future<void> _addQuestion() async {
    final q = await Navigator.push<Question>(
      context,
      MaterialPageRoute(builder: (_) => const AddQuestionScreen()),
    );

    if (q != null && mounted) {
      setState(() => _questions.add(q));
    }
  }

  // ================= PREVIEW: REMOVE or EDIT =================
  void _removeQuestion(int idx) {
    setState(() => _questions.removeAt(idx));
  }

  Future<void> _editQuestion(int idx) async {
    final existingQuestion = _questions[idx];

    final edited = await Navigator.push<Question>(
      context,
      MaterialPageRoute(
        builder: (_) => AddQuestionScreen(existingQuestion: existingQuestion),
      ),
    );

    if (edited != null && mounted) {
      setState(() {
        _questions[idx] = edited;
      });
    }
  }

  void _filterClassesByYear(int year) {
    final filtered = widget.classes.where((c) {
      final dbYear = int.tryParse(c['year'].toString());
      return dbYear == year;
    }).toList();

    setState(() {
      _selectedYear = year;
      _filteredClasses = filtered;
      _selectedClass = null;
    });
  }

  // ================= SAVE & RETURN (with DB writes) =================
  Future<void> _saveExamAndQuestions() async {
    if (_saving) return;

    if (widget.classes.isEmpty) {
      _msg('No classes available');
      return;
    }

    if (_selectedClass == null) {
      _msg('Please select a class');
      return;
    }

    final title = titleController.text.trim();
    final durationText = durationController.text.trim();

    if (title.isEmpty ||
        durationText.isEmpty ||
        selectedDate == null ||
        selectedTime == null ||
        _questions.isEmpty) {
      _msg('Fill all fields and add at least one question');
      return;
    }

    final duration = int.tryParse(durationText);
    if (duration == null || duration <= 0) {
      _msg('Enter a valid duration');
      return;
    }

    final localStart = DateTime(
      selectedDate!.year,
      selectedDate!.month,
      selectedDate!.day,
      selectedTime!.hour,
      selectedTime!.minute,
    );

    if (localStart.isBefore(DateTime.now().add(const Duration(minutes: 1)))) {
      _msg('Please select a start time at least 1 minute from now');
      return;
    }

    // confirm
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Confirm Create Exam'),
        content: Text(
          'Create exam "$title" for class ${_selectedClass!['department']}_${_selectedClass!['section']} with ${_questions.length} questions?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    setState(() => _saving = true);

    try {
      final supabase = Supabase.instance.client;
      final user = supabase.auth.currentUser;
      if (user == null) throw Exception('Not authenticated');

      // convert times
      final utcStart = localStart.toUtc().toIso8601String();

      // 1) insert exam
      final examInsert = {
        'title': title,
        'class_id': _selectedClass!['id'],
        'teacher_id': user.id,
        'start_time': utcStart,
        'duration_minutes': duration,
        'enable_camera_monitoring': _enableCameraMonitoring,
        'is_deleted': false,
        'is_stopped': true,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      };

      final examRes = await supabase
          .from('exams')
          .insert(examInsert)
          .select('id')
          .single();

      final examId = examRes['id'] as String;

      // 2) prepare questions payload
      final List<Map<String, dynamic>> questionRows = [];
      for (int i = 0; i < _questions.length; i++) {
        final q = _questions[i];
        questionRows.add({
          'exam_id': examId,
          'question_text': q.text ?? '',
          'question_image': q.imagePath,
          'options': q.options, // array
          'correct_answers': q.correctAnswers, // array of ints
          'marks': q.marks,
          'question_type': q.type == QuestionType.single ? 'single' : 'multi',
          'order_index': i,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
      }

      final qInsRes = await supabase
          .from('questions')
          .insert(questionRows)
          .select();

      if (qInsRes == null) {
        throw Exception('Failed to insert questions');
      }

      final createdExam = Exam(
        id: examId,
        title: title,
        durationMinutes: duration,
        startTime: DateTime.parse(utcStart).toUtc(),
        isStopped: true,
      );

      Navigator.pop(context, createdExam);
    } catch (e) {
      _msg('Save failed: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _msg(String m) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        content: Text(
          m,
          softWrap: true,
          maxLines: 5,
          overflow: TextOverflow.visible,
        ),
      ),
    );
  }

  // ================= TEMPLATE DOWNLOAD =================
  Future<void> _downloadTemplate() async {
    try {
      final csv = StringBuffer();
      csv.writeln('question_text,options,type,correct_answers,marks');

      // sample rows (options are pipe separated)
      csv.writeln('What is 2+2?,1|2|3|4,single,D,1');
      csv.writeln('Capital of India?,Delhi|Mumbai|Chennai|Kolkata,single,A,1');
      csv.writeln('Select primes,2|3|4|5,multi,A,C,2');
      csv.writeln('Choose vowels,A|B|C|E,multi,A,D,2');

      final now = DateTime.now();
      final fname =
          'exam_questions_template_${DateFormat('yyyyMMdd_HHmm').format(now)}.csv';

      File file;
      if (Platform.isAndroid) {
        final dir = Directory('/storage/emulated/0/Download');
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        file = File(p.join(dir.path, fname));
      } else {
        final dir = Directory.systemTemp;
        file = File(p.join(dir.path, fname));
      }

      await file.writeAsString(csv.toString(), flush: true);
      _msg('Template saved: ${file.path}');
    } catch (e) {
      _msg('Failed to save template: ${e.toString()}');
    }
  }

  // ================= UPLOAD: CSV / XLSX =================
  Future<void> _pickExcelFile() async {
    if (_processingUpload) return;
    setState(() => _processingUpload = true);

    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xlsx', 'xls'],
        withData: true,
      );

      if (res == null || res.files.isEmpty) {
        setState(() => _processingUpload = false);
        return; // user cancelled
      }

      final fileBytes = res.files.single.bytes;
      final filePath = res.files.single.path;
      final ext = (filePath != null)
          ? p.extension(filePath).toLowerCase()
          : '.csv';

      List<String> lines = [];

      if (ext == '.csv' || ext == '.txt') {
        String content;
        if (fileBytes != null) {
          content = utf8.decode(fileBytes);
        } else if (filePath != null) {
          content = await File(filePath).readAsString();
        } else {
          throw Exception('Unable to read file');
        }
        lines = content.replaceAll('\r\n', '\n').split('\n');
      } else if (ext == '.xlsx' || ext == '.xls') {
        if (filePath == null) throw Exception('Unable to read Excel file');

        final bytes = await File(filePath).readAsBytes();
        final excel = Excel.decodeBytes(bytes);

        final sheetName = excel.tables.keys.first;
        final sheet = excel.tables[sheetName];
        if (sheet == null || sheet.rows.isEmpty)
          throw Exception('Excel sheet is empty');

        for (final row in sheet.rows) {
          final values = row.map((c) => (c?.value ?? '').toString()).toList();
          // join using comma — fields that contain commas should be quoted in CSV
          lines.add(values.join(','));
        }
      } else {
        throw Exception('Unsupported file type: $ext');
      }

      // Trim empty trailing lines
      lines = lines.map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
      if (lines.isEmpty) throw Exception('File is empty');

      // Expect header in first line (new header)
      final header = _splitCsvLine(lines.first);
      final expectedHeader = [
        'question_text',
        'options',
        'type',
        'correct_answers',
        'marks',
      ];

      final normalizedHeader = header
          .map((h) => h.toString().toLowerCase().trim())
          .toList();

      bool headerOk = true;
      if (normalizedHeader.length < expectedHeader.length) headerOk = false;
      for (
        int i = 0;
        i < expectedHeader.length && i < normalizedHeader.length;
        i++
      ) {
        if (normalizedHeader[i] != expectedHeader[i]) {
          headerOk = false;
          break;
        }
      }

      if (!headerOk) {
        throw Exception(
          'Invalid header. Expected: ${expectedHeader.join(', ')}',
        );
      }

      final List<Question> parsed = [];
      final List<String> errors = [];
      final int maxRows = 100;

      for (int i = 1; i < lines.length && parsed.length < maxRows; i++) {
        final line = lines[i];
        final cols = _splitCsvLine(line);

        if (cols.length < expectedHeader.length) {
          errors.add('Line ${i + 1}: too few columns');
          continue;
        }

        final questionText = cols[0].trim();
        final optionsRaw = cols[1].trim();
        final typeRaw = cols[2].trim().toLowerCase();
        final correctRaw = cols[3].trim();
        final marksRaw = cols[4].trim();

        if (questionText.isEmpty ||
            optionsRaw.isEmpty ||
            typeRaw.isEmpty ||
            correctRaw.isEmpty ||
            marksRaw.isEmpty) {
          errors.add('Line ${i + 1}: missing required fields');
          continue;
        }

        if (typeRaw != 'single' && typeRaw != 'multi') {
          errors.add('Line ${i + 1}: type must be "single" or "multi"');
          continue;
        }

        final options = optionsRaw
            .split('|')
            .map((o) => o.trim())
            .where((o) => o.isNotEmpty)
            .toList();

        if (options.length < 2 || options.length > 8) {
          errors.add(
            'Line ${i + 1}: options must be between 2 and 8 (found ${options.length})',
          );
          continue;
        }

        final marks = int.tryParse(marksRaw);
        if (marks == null || marks <= 0) {
          errors.add('Line ${i + 1}: marks must be a positive integer');
          continue;
        }

        final correctIndices = _parseCorrectAnswers(
          correctRaw,
          options,
          i + 1,
          errors,
        );
        if (correctIndices.isEmpty) continue;

        if (typeRaw == 'single' && correctIndices.length != 1) {
          errors.add(
            'Line ${i + 1}: single type must have exactly one correct answer',
          );
          continue;
        }

        final q = Question(
          id: '',
          examId: null,
          text: questionText,
          imagePath: null,
          type: typeRaw == 'single' ? QuestionType.single : QuestionType.multi,
          marks: marks,
          options: options,
          correctAnswers: correctIndices,
          optionOrder: List.generate(options.length, (i) => i),
        );

        parsed.add(q);
      }

      final addedCount = parsed.length;
      if (addedCount > 0) {
        setState(() => _questions.addAll(parsed));
      }

      final sb = StringBuffer();
      sb.writeln('Parsed rows: ${lines.length - 1}');
      sb.writeln('Added questions: $addedCount');
      if (errors.isNotEmpty) {
        sb.writeln('');
        sb.writeln('Errors:');
        for (final e in errors.take(40)) sb.writeln('- $e');
        if (errors.length > 40)
          sb.writeln('... ${errors.length - 40} more errors');
      }

      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Upload Result'),
          content: SingleChildScrollView(child: Text(sb.toString())),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      _msg('Upload failed: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _processingUpload = false);
    }
  }

  /// Helper: rudimentary CSV splitter that handles simple quoted fields.
  List<String> _splitCsvLine(String line) {
    final List<String> parts = [];
    final buffer = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buffer.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
        continue;
      }

      if (ch == ',' && !inQuotes) {
        parts.add(buffer.toString());
        buffer.clear();
        continue;
      }
      buffer.write(ch);
    }
    parts.add(buffer.toString());
    return parts;
  }

  /// Parse correct answers token (A,B,1,2, option text etc). Appends to errors list on failure.
  List<int> _parseCorrectAnswers(
    String raw,
    List<String> options,
    int lineNumber,
    List<String> errors,
  ) {
    final tokens = raw
        .split(RegExp(r'[,\s]+'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final result = <int>{};
    final maxLetter = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';

    for (final t in tokens) {
      final up = t.toUpperCase();
      // letter like A..H (depending on options length)
      if (RegExp(r'^[A-Z]$').hasMatch(up)) {
        final idx = maxLetter.indexOf(up);
        if (idx >= 0 && idx < options.length) {
          result.add(idx);
        } else {
          errors.add('Line $lineNumber: invalid option letter "$t"');
        }
        continue;
      }

      // numeric index 1..N
      if (RegExp(r'^[1-9]\d*$').hasMatch(t)) {
        final n = int.tryParse(t);
        if (n != null && n >= 1 && n <= options.length) {
          result.add(n - 1);
        } else {
          errors.add(
            'Line $lineNumber: numeric correct answer out of range "$t"',
          );
        }
        continue;
      }

      // fallback: try to match option text exactly (case-insensitive)
      final lower = t.toLowerCase();
      final matchIndex = options.indexWhere(
        (opt) => opt.toLowerCase() == lower,
      );
      if (matchIndex >= 0) {
        result.add(matchIndex);
      } else {
        errors.add('Line $lineNumber: unable to parse correct answer "$t"');
      }
    }

    final sorted = result.toList()..sort();
    return sorted;
  }

  // ================= CLEANUP =================
  @override
  void dispose() {
    titleController.dispose();
    durationController.dispose();
    super.dispose();
  }

  // ================= UI =================
  @override
  Widget build(BuildContext context) {
    final dateText = selectedDate == null
        ? 'Select Exam Date'
        : DateFormat('dd/MM/yyyy').format(selectedDate!);
    final timeText = selectedTime == null
        ? 'Select Exam Time'
        : '${selectedTime!.hour.toString().padLeft(2, '0')}:${selectedTime!.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(title: const Text('Create Exam')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            // -------- SELECT YEAR ----------
            DropdownButtonFormField<int>(
              value: _selectedYear,
              decoration: const InputDecoration(
                labelText: 'Select Year',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 1, child: Text('1st Year')),
                DropdownMenuItem(value: 2, child: Text('2nd Year')),
                DropdownMenuItem(value: 3, child: Text('3rd Year')),
                DropdownMenuItem(value: 4, child: Text('4th Year')),
              ],
              onChanged: (year) {
                if (year != null) {
                  _filterClassesByYear(year);
                }
              },
            ),

            const SizedBox(height: 16),

            // -------- SELECT CLASS ----------
            DropdownButtonFormField<Map<String, dynamic>>(
              value: _filteredClasses.contains(_selectedClass) ? _selectedClass : null,
              items: _filteredClasses
                  .map(
                    (c) => DropdownMenuItem(
                      value: c,
                      child: Text('${c['department']}_${c['section']}'),
                    ),
                  )
                  .toList(),
              onChanged: _selectedYear == null
                  ? null
                  : (v) => setState(() => _selectedClass = v),
              decoration: const InputDecoration(
                labelText: 'Select Class',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),
            TextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: 'Exam Title'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: durationController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Duration (minutes)',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _pickDate,
                    child: Text(dateText),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _pickTime,
                    child: Text(timeText),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'Questions (${_questions.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _addQuestion,
              icon: const Icon(Icons.add),
              label: const Text('Add Question'),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _processingUpload ? null : _pickExcelFile,
              icon: const Icon(Icons.upload_file),
              label: Text(
                _processingUpload ? 'Processing...' : 'Upload Excel / CSV',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.table_chart),
              label: const Text('View Excel Upload Template'),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ExcelTemplatePreviewScreen(),
                  ),
                );
              },
            ),

            const SizedBox(height: 16),

            // PREVIEW LIST
            if (_questions.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'Preview Questions',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _questions.length,
                onReorder: (oldIndex, newIndex) {
                  setState(() {
                    if (newIndex > oldIndex) newIndex -= 1;
                    final item = _questions.removeAt(oldIndex);
                    _questions.insert(newIndex, item);
                  });
                },
                itemBuilder: (context, index) {
                  final q = _questions[index];
                  return Card(
                    key: ValueKey('q_$index'),
                    child: ListTile(
                      title: Text('${index + 1}. ${q.text ?? ''}'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 6),
                          ...List.generate(q.options.length, (i) {
                            final isCorrect = q.correctAnswers.contains(i);
                            return Row(
                              children: [
                                Text(
                                  '${String.fromCharCode(65 + i)}. ${q.options[i]}',
                                ),
                                if (isCorrect)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 8.0),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(6),
                                        color: Colors.green.shade100,
                                      ),
                                      child: const Text(
                                        'Correct',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          }),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit),
                            onPressed: () => _editQuestion(index),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete),
                            onPressed: () => _removeQuestion(index),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
            ],

            // Camera monitoring appears only once (here)
            CheckboxListTile(
              value: _enableCameraMonitoring,
              onChanged: (v) {
                setState(() => _enableCameraMonitoring = v ?? false);
              },
              title: const Text(
                'Enable Camera Monitoring (Optional)',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Front camera will capture periodic snapshots during the exam',
              ),
              controlAffinity: ListTileControlAffinity.leading,
            ),

            const SizedBox(height: 16),

            ElevatedButton.icon(
              onPressed: _saving
                  ? null
                  : () async => await _saveExamAndQuestions(),
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: Text(_saving ? 'Saving...' : 'Save Exam & Questions'),
            ),
          ],
        ),
      ),
    );
  }
}
