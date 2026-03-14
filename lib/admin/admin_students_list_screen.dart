import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminStudentsListScreen extends StatefulWidget {
  final String classId;
  final String className;
  final String section;

  const AdminStudentsListScreen({
    super.key,
    required this.classId,
    required this.className,
    required this.section,
  });

  @override
  State<AdminStudentsListScreen> createState() =>
      _AdminStudentsListScreenState();
}

class _AdminStudentsListScreenState extends State<AdminStudentsListScreen> {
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

      // 1️⃣ Get student IDs mapped to this class
      final mappings = await client
          .from('student_class_map')
          .select('student_id')
          .eq('class_id', widget.classId);

      if (mappings.isEmpty) {
        if (!mounted) return;
        setState(() {
          _students = [];
          _loading = false;
        });
        return;
      }

      final studentIds = mappings
          .map((m) => m['student_id'] as String)
          .toList();

      // 2️⃣ Fetch student profiles
      final res = await client
          .from('profiles')
          .select('id, name, reg_no, year, semester, srm_mail, contact')
          .eq('role', 'student')
          .inFilter('id', studentIds)
          .order('reg_no');

      if (!mounted) return;

      setState(() {
        _students = List<Map<String, dynamic>>.from(res);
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
