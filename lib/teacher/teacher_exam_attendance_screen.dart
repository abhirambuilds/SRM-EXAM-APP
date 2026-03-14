import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'teacher_student_result_detail_screen.dart';

class TeacherExamAttendanceScreen extends StatefulWidget {
  final String examId;
  final String examTitle;
  final String classId;

  const TeacherExamAttendanceScreen({
    super.key,
    required this.examId,
    required this.examTitle,
    required this.classId,
  });

  @override
  State<TeacherExamAttendanceScreen> createState() =>
      _TeacherExamAttendanceScreenState();
}

class _TeacherExamAttendanceScreenState
    extends State<TeacherExamAttendanceScreen> {
  bool _loading = true;

  List<Map<String, dynamic>> _present = [];
  List<Map<String, dynamic>> _absent = [];
  List<Map<String, dynamic>> _blocked = [];

  String _classLabel = '';

  @override
  void initState() {
    super.initState();
    _loadAttendance();
  }

  // ================= LOAD ATTENDANCE =================

  Future<void> _loadAttendance() async {
    try {
      final client = Supabase.instance.client;

      final classRes = await client
          .from('classes')
          .select('class_name, section')
          .eq('id', widget.classId)
          .single();

      _classLabel = classRes['section'] != null
          ? '${classRes['class_name']} • ${classRes['section']}'
          : classRes['class_name'];
// 1️⃣ Get enrolled students from student_class_map (WORKS FOR ELECTIVE + NORMAL)
final mapRows = await client
    .from('student_class_map')
    .select('student_id')
    .eq('class_id', widget.classId);
  // Students who actually opened the exam
final sessionRows = await client
    .from('exam_sessions')
    .select('student_id')
    .eq('exam_id', widget.examId);

final submissionRows = await client
    .from('submissions')
    .select('student_id')
    .eq('exam_id', widget.examId);

// Combine ALL possible participants
final studentIds = <String>{
  ...mapRows.map((e) => e['student_id'] as String),
  ...sessionRows.map((e) => e['student_id'] as String),
  ...submissionRows.map((e) => e['student_id'] as String),
}.toList();


if (studentIds.isEmpty) {
  if (!mounted) return;
  setState(() {
    _present = [];
    _absent = [];
    _blocked = [];
    _loading = false;
  });
  return;
}

// 2️⃣ Fetch student profiles
final students = await client
    .from('profiles')
    .select('id, reg_no, name')
    .inFilter('id', studentIds)
    .eq('is_active', true)
    .order('reg_no');


      final submissions = await client
          .from('submissions')
          .select('student_id, score, auto_submit_reason')
          .eq('exam_id', widget.examId);

      final Map<String, Map<String, dynamic>> submissionMap = {
        for (final s in submissions)
          s['student_id']: {
            'score': s['score'],
            'reason': s['auto_submit_reason'] ?? 'normal',
          },
      };

      final submittedIds = submissionMap.keys.toSet();

      final blocks = await client
          .from('exam_blocks')
          .select('student_id')
          .eq('exam_id', widget.examId);

      final blockedIds = {for (final b in blocks) b['student_id'] as String};

      final List<Map<String, dynamic>> present = [];
      final List<Map<String, dynamic>> absent = [];
      final List<Map<String, dynamic>> blocked = [];

      for (final student in students) {
        final id = student['id'];

        if (blockedIds.contains(id)) {
          blocked.add({'regNo': student['reg_no'], 'name': student['name']});
          continue;
        }

        if (submittedIds.contains(id)) {
          final sub = submissionMap[id]!;

          present.add({
            'studentId': id, // 🔴 IMPORTANT
            'regNo': student['reg_no'],
            'name': student['name'],
            'score': sub['score'],
            'reason': sub['reason'],
          });
        } else {
          absent.add({'regNo': student['reg_no'], 'name': student['name']});
        }
      }

      if (!mounted) return;

      setState(() {
        _present = present;
        _absent = absent;
        _blocked = blocked;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load attendance: $e')),
      );
    }
  }

  // ================= FORMAT =================

  String _formatReason(String r) {
    switch (r) {
      case 'time_over':
        return 'Time Over';
      case 'teacher_stop':
        return 'Stopped by Teacher';
      case 'malpractice':
        return 'Malpractice';
      case 'network_lost':
        return 'Network Issue';
      default:
        return 'Submitted';
    }
  }

  Color _reasonColor(String r) {
    switch (r) {
      case 'normal':
        return Colors.green;
      case 'network_lost':
        return Colors.deepOrange;
      default:
        return Colors.red;
    }
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exam Attendance')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  widget.examTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (_classLabel.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(_classLabel, style: const TextStyle(color: Colors.grey)),
                ],
                const SizedBox(height: 24),

                _sectionTitle('Present', _present.length, Colors.green),
                ..._present.map(_presentTile),

                const SizedBox(height: 32),

                _sectionTitle('Blocked', _blocked.length, Colors.red),
                ..._blocked.map(
                  (s) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.block, color: Colors.red),
                      title: Text('${s['regNo']} • ${s['name']}'),
                      subtitle: const Text('Blocked by faculty'),
                    ),
                  ),
                ),

                const SizedBox(height: 32),

                _sectionTitle('Absent', _absent.length, Colors.orange),
                ..._absent.map(
                  (s) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.cancel, color: Colors.orange),
                      title: Text('${s['regNo']} • ${s['name']}'),
                      subtitle: const Text('Did not enter exam'),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _sectionTitle(String t, int c, Color color) {
    return Text(
      '$t ($c)',
      style: TextStyle(fontWeight: FontWeight.w600, color: color),
    );
  }

  Widget _presentTile(Map<String, dynamic> s) {
    return Card(
      child: ListTile(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TeacherStudentResultDetailScreen(
                examId: widget.examId,
                studentId: s['studentId'],
                studentName: s['name'],
                regNo: s['regNo'],
              ),
            ),
          );
        },
        leading: const Icon(Icons.check_circle, color: Colors.green),
        title: Text('${s['regNo']} • ${s['name']}'),
        subtitle: Text(
          _formatReason(s['reason']),
          style: TextStyle(color: _reasonColor(s['reason'])),
        ),
        trailing: Text(
          'Score: ${s['score']}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}