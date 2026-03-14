import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'teacher_class_students_screen.dart';

class TeacherMappedClassesScreen extends StatefulWidget {
  const TeacherMappedClassesScreen({super.key});

  @override
  State<TeacherMappedClassesScreen> createState() =>
      _TeacherMappedClassesScreenState();
}

class _TeacherMappedClassesScreenState
    extends State<TeacherMappedClassesScreen> {

  bool _loading = true;

  /// All mapped classes
  List<Map<String, dynamic>> _allMappedClasses = [];

  /// Filtered classes after selecting year
  List<Map<String, dynamic>> _filteredClasses = [];

  int? _selectedYear;

  @override
  void initState() {
    super.initState();
    _loadMappedClasses();
  }

  // ================= LOAD TEACHER MAPPED CLASSES =================

  Future<void> _loadMappedClasses() async {
    final client = Supabase.instance.client;
    final teacherId = client.auth.currentUser!.id;

    // 1️⃣ Get mapped class ids
    final mapRes = await client
        .from('teacher_class_map')
        .select('class_id')
        .eq('teacher_id', teacherId);

    if (mapRes.isEmpty) {
      setState(() {
        _allMappedClasses = [];
        _loading = false;
      });
      return;
    }

    final classIds =
        mapRes.map((e) => e['class_id'] as String).toList();

    // 2️⃣ Fetch class details
    final classRes = await client
        .from('classes')
        .select('id, department, section, year')
        .inFilter('id', classIds)
        .order('year')
        .order('department')
        .order('section');

    if (!mounted) return;

    setState(() {
      _allMappedClasses = List<Map<String, dynamic>>.from(classRes);
      _filteredClasses = [];
      _selectedYear = null;
      _loading = false;
    });
  }

  // ================= YEAR FILTER =================

  void _filterByYear(int year) {
    final filtered =
        _allMappedClasses.where((c) => c['year'] == year).toList();

    setState(() {
      _selectedYear = year;
      _filteredClasses = filtered;
    });
  }

  // ================= YEAR SUFFIX =================

  String _suffix(int n) {
    if (n == 1) return "st";
    if (n == 2) return "nd";
    if (n == 3) return "rd";
    return "th";
  }

  // ================= YEAR SELECTOR UI =================

  Widget _yearSelector() {
    Widget buildYearTile(int year) {
      return Card(
        elevation: 2,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          leading: const Icon(Icons.school, size: 28, color: Colors.blue),
          title: Text(
            "$year${_suffix(year)} Year Classes",
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          trailing: const Icon(Icons.arrow_forward_ios, size: 18),
          onTap: () => _filterByYear(year),
        ),
      );
    }

    return ListView(
      children: [
        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Text(
            "Select Academic Year",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        buildYearTile(1),
        buildYearTile(2),
        buildYearTile(3),
        buildYearTile(4),
      ],
    );
  }

  // ================= CLASS LIST =================

  Widget _classList() {
    if (_filteredClasses.isEmpty) {
      return const Center(
        child: Text(
          'No classes mapped in this year',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _filteredClasses.length,
      itemBuilder: (context, index) {
        final c = _filteredClasses[index];

        final displayName =
            "${c['department']}_${c['section']}";

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            title: Text(
              displayName,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TeacherClassStudentsScreen(
                    classId: c['id'],
                    className: displayName,
                    section: c['section'],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Classes')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _allMappedClasses.isEmpty
              ? const Center(
                  child: Text(
                    'No classes mapped to you',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                )
              : _selectedYear == null
                  ? _yearSelector()
                  : _classList(),
    );
  }
}
