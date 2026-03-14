import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TeacherClassStudentsScreen extends StatefulWidget {
  final String classId;
  final String className;
  final String section;

  const TeacherClassStudentsScreen({
    super.key,
    required this.classId,
    required this.className,
    required this.section,
  });

  @override
  State<TeacherClassStudentsScreen> createState() =>
      _TeacherClassStudentsScreenState();
}

class _TeacherClassStudentsScreenState
    extends State<TeacherClassStudentsScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _students = [];

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  // ================= LOAD STUDENTS =================

  Future<void> _loadStudents() async {
    try {
      final client = Supabase.instance.client;

      // 1️⃣ get student ids enrolled in this class
      final mapRes = await client
          .from('student_class_map')
          .select('student_id')
          .eq('class_id', widget.classId);

      if (mapRes.isEmpty) {
        if (!mounted) return;
        setState(() {
          _students = [];
          _loading = false;
        });
        return;
      }

      final studentIds = mapRes.map((e) => e['student_id'] as String).toList();

      // 2️⃣ fetch student profiles
      final profileRes = await client
          .from('profiles')
          .select('id, name, reg_no, year, semester, srm_mail, contact')
          .inFilter('id', studentIds)
          .eq('role', 'student')
          .order('reg_no');

      if (!mounted) return;

      setState(() {
        _students = List<Map<String, dynamic>>.from(profileRes);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to load students: $e')));
    }
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.className} (Section ${widget.section})'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _students.isEmpty
          ? const Center(
              child: Text(
                'No students found',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _students.length,
              itemBuilder: (context, index) {
                final s = _students[index];

                return Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s['name'] ?? '-',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          s['reg_no'] ?? '-',
                          style: const TextStyle(color: Colors.grey),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Year: ${s['year']}  |  Semester: ${s['semester']}',
                        ),
                        Text('SRM Mail: ${s['srm_mail']}'),
                        Text('Contact: ${s['contact'] ?? '-'}'),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
