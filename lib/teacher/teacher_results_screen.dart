// teacher_results_screen.dart
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'teacher_exam_attendance_screen.dart';

class TeacherResultsScreen extends StatefulWidget {
  const TeacherResultsScreen({super.key});

  @override
  State<TeacherResultsScreen> createState() => _TeacherResultsScreenState();
}

class _TeacherResultsScreenState extends State<TeacherResultsScreen> {
  bool _loading = true;
  String? _publishingExamId;
  String? _downloadingExamId;

  final List<Map<String, dynamic>> _exams = [];

  @override
  void initState() {
    super.initState();
    _loadCompletedExams();
  }

  // ================= LOAD COMPLETED EXAMS =================

  Future<void> _loadCompletedExams() async {
    try {
      final client = Supabase.instance.client;
      final teacherId = client.auth.currentUser!.id;

      final res = await client
          .from('exams')
          .select(
            'id, title, class_id, results_published, start_time, duration_minutes, is_stopped, is_deleted',
          )
          .eq('teacher_id', teacherId)
          .eq('is_deleted', false)
          .order('start_time', ascending: false);

      final nowUtc = DateTime.now().toUtc();
      final List<Map<String, dynamic>> completed = [];

      for (final e in res) {
        final start = DateTime.parse(e['start_time']).toUtc();
        final duration = e['duration_minutes'] as int;
        final end = start.add(Duration(minutes: duration));

        final bool stopped = e['is_stopped'] == true;
        final bool resultsPublished = e['results_published'] == true;

        // Completed only if:
        // 1) time actually finished
        // 2) teacher stopped AFTER it started
        // 3) results published
        if (nowUtc.isAfter(end) ||
            (stopped && nowUtc.isAfter(start)) ||
            resultsPublished) {
          completed.add(Map<String, dynamic>.from(e));
        }
      }

      if (!mounted) return;

      setState(() {
        _exams
          ..clear()
          ..addAll(completed);
        _loading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() => _loading = false);
      _msg('Failed to load exams: ${err.toString()}');
    }
  }

  // ================= DOWNLOAD RESULTS (EXCEL) =================
  /// Columns:
  /// Class | Register No | Student Name | SRM Mail | Score
  ///
  /// NOTE:
  /// - On Android using a "save file" dialog via file picker may produce content:// URIs
  ///   and lead to platform plugin issues. To avoid corruption/0KB files we:
  ///   1) generate the XLSX bytes
  ///   2) write to the app documents directory (guaranteed writable)
  ///   3) open the platform share sheet so user can Save/Open/Move the file
  Future<void> _downloadResultsExcel(Map<String, dynamic> exam) async {
    if (_downloadingExamId != null) return;
    setState(() => _downloadingExamId = exam['id']);

    try {
      final client = Supabase.instance.client;

      // 1) Class info
      final classRow = await client
          .from('classes')
          .select('name, section')
          .eq('id', exam['class_id'])
          .maybeSingle();

      final className = classRow == null
          ? ''
          : '${classRow['name'] ?? ''}${classRow['section'] != null && (classRow['section'] as String).trim().isNotEmpty ? ' • ${classRow['section']}' : ''}';

      // 2) Submissions + profiles
      // 1️⃣ Get full roster (VERY IMPORTANT — elective safe)
final mapRows = await client
    .from('student_class_map')
    .select('student_id')
    .eq('class_id', exam['class_id']);

final studentIds =
    mapRows.map((e) => e['student_id'] as String).toList();

if (studentIds.isEmpty) {
  _msg('No students enrolled in this class');
  return;
}

// 2️⃣ Fetch student profiles
final students = await client
    .from('profiles')
    .select('id, name, reg_no, srm_mail')
    .inFilter('id', studentIds)
    .order('reg_no');

// 3️⃣ Fetch submissions (scores)
final subs = await client
    .from('submissions')
    .select('student_id, score')
    .eq('exam_id', exam['id']);

// Build score lookup
final Map<String, int> scoreMap = {
  for (final s in subs) s['student_id']: (s['score'] ?? 0) as int
};


      // 3) Build Excel workbook
      final excel = Excel.createExcel();
      // use the default sheet produced by the package
      final String sheetName = excel.sheets.keys.first;
      final Sheet sheet = excel[sheetName]!;

      // Write header row
      final header = [
        'Class',
        'Register No',
        'Student Name',
        'SRM Mail',
        'Score',
      ];
      sheet.appendRow(header);

      for (final s in students) {
  final id = s['id'];
  final regNo = s['reg_no'] ?? '';
  final name = s['name'] ?? '';
  final mail = s['srm_mail'] ?? '';

  final score = scoreMap[id]?.toString() ?? '0';

  sheet.appendRow([className, regNo, name, mail, score]);
}


      // 4) Encode to bytes
      final bytes = excel.encode();
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Excel generation failed (empty bytes).');
      }

      // 5) Save to application documents directory (safe & writable)
      final dir = await getApplicationDocumentsDirectory();
      final safeTitle = (exam['title'] as String? ?? 'exam').replaceAll(
        RegExp(r'[^A-Za-z0-9_]'),
        '_',
      );
      final filename =
          'results_${safeTitle}_${DateTime.now().millisecondsSinceEpoch}.xlsx';
      final filePath = '${dir.path}${Platform.pathSeparator}$filename';
      final file = File(filePath);

      await file.writeAsBytes(bytes, flush: true);

      // 6) Let the user share / save the file using the platform share sheet
      //    This avoids file picker save bugs on Android and gives users options on iOS.
      final box = context.findRenderObject() as RenderBox?;

      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'Exam Results: ${exam['title']}',
        sharePositionOrigin: box!.localToGlobal(Offset.zero) & box.size,
      );

      _msg('Excel generated and share sheet opened');
    } catch (err) {
      // show the error message (kept brief)
      _msg('Failed to export Excel: ${err.toString()}');
    } finally {
      if (mounted) setState(() => _downloadingExamId = null);
    }
  }

  // ================= PUBLISH RESULTS =================

  Future<void> _publishResults(String examId) async {
    if (_publishingExamId != null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Publish Results'),
        content: const Text(
          'Results will be published to students.\n\nThis action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Publish'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _publishingExamId = examId);

    try {
      await Supabase.instance.client
          .from('exams')
          .update({
            'is_stopped': true,
            'results_published': true,
            'results_published_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', examId);

      _msg('Results published');
      _loadCompletedExams();
    } catch (err) {
      _msg('Publish failed: ${err.toString()}');
    } finally {
      if (mounted) setState(() => _publishingExamId = null);
    }
  }

  void _msg(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exam Results')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _exams.isEmpty
          ? const Center(
              child: Text(
                'No completed exams yet',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _exams.length,
              itemBuilder: (context, index) {
                final e = _exams[index];
                final published = e['results_published'] == true;
                final start = e['start_time'] != null
                    ? DateTime.parse(e['start_time']).toLocal()
                    : null;

                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e['title'] ?? '',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (start != null)
                          Text(
                            'Date: ${start.day}/${start.month}/${start.year}',
                            style: const TextStyle(color: Colors.grey),
                          ),
                        if (e['duration_minutes'] != null)
                          Text(
                            'Duration: ${e['duration_minutes']} mins',
                            style: const TextStyle(color: Colors.grey),
                          ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.people),
                          label: const Text('View Attendance'),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => TeacherExamAttendanceScreen(
                                  examId: e['id'],
                                  examTitle: e['title'],
                                  classId: e['class_id'],
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          icon: _downloadingExamId == e['id']
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.download),
                          label: Text(
                            _downloadingExamId == e['id']
                                ? 'Preparing...'
                                : 'Download Results (XLSX)',
                          ),
                          onPressed: _downloadingExamId == e['id']
                              ? null
                              : () => _downloadResultsExcel(e),
                        ),
                        const SizedBox(height: 12),
                        if (!published)
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                            ),
                            onPressed: _publishingExamId == e['id']
                                ? null
                                : () => _publishResults(e['id']),
                            child: _publishingExamId == e['id']
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Publish Results'),
                          )
                        else
                          const Text(
                            'Results Published',
                            style: TextStyle(
                              color: Colors.green,
                              fontWeight: FontWeight.w600,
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
