import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TeacherClassMapScreen extends StatefulWidget {
  const TeacherClassMapScreen({super.key});

  @override
  State<TeacherClassMapScreen> createState() => _TeacherClassMapScreenState();
}

class _TeacherClassMapScreenState extends State<TeacherClassMapScreen> {
  bool _loading = true;

  /// all unmapped classes
  List<Map<String, dynamic>> _allClasses = [];

  /// classes shown after selecting year
  List<Map<String, dynamic>> _filteredClasses = [];

  /// Selected class IDs
  final Set<String> _selectedClassIds = {};

  int? _selectedYear;

  @override
  void initState() {
    super.initState();
    _loadAvailableClasses();
  }

  // ================= LOAD ONLY AVAILABLE CLASSES =================

  Future<void> _loadAvailableClasses() async {
    final client = Supabase.instance.client;
    final teacherId = client.auth.currentUser!.id;

    // 1️⃣ Already mapped classes
    final mapRes = await client
        .from('teacher_class_map')
        .select('class_id')
        .eq('teacher_id', teacherId);

    final mappedIds = mapRes.map((e) => e['class_id'] as String).toSet();

    // 2️⃣ Load all classes
    final classesRes = await client
        .from('classes')
        .select()
        .order('year')
        .order('department')
        .order('section');

    // 3️⃣ Remove already mapped
    final available = <Map<String, dynamic>>[];

    for (final c in classesRes) {
      if (!mappedIds.contains(c['id'])) {
        available.add(Map<String, dynamic>.from(c));
      }
    }

    if (!mounted) return;

    setState(() {
      _allClasses = available;
      _filteredClasses = [];
      _selectedYear = null;
      _selectedClassIds.clear();
      _loading = false;
    });
  }

  // ================= FILTER BY YEAR =================

  void _filterByYear(int year) {
    final filtered = _allClasses.where((c) => c['year'] == year).toList();

    setState(() {
      _selectedYear = year;
      _filteredClasses = filtered;
      _selectedClassIds.clear();
    });
  }

  String _suffix(int n) {
    if (n == 1) return "st";
    if (n == 2) return "nd";
    if (n == 3) return "rd";
    return "th";
  }

  // ================= MAP + SYNC SECTIONS =================

  Future<void> _mapSelectedClasses() async {
    if (_selectedClassIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one class')),
      );
      return;
    }

    final client = Supabase.instance.client;
    final teacherId = client.auth.currentUser!.id;

    // 1️⃣ Insert mappings
    for (final classId in _selectedClassIds) {
      await client.from('teacher_class_map').insert({
        'teacher_id': teacherId,
        'class_id': classId,
      });
    }

    // 2️⃣ Sync sections
    final classRes = await client
        .from('classes')
        .select('section')
        .inFilter('id', _selectedClassIds.toList());

    final newSections = classRes.map((e) => e['section']).toSet();

    final faculty = await client
        .from('faculty_profiles')
        .select('sections')
        .eq('id', teacherId)
        .single();

    final existingSections = (faculty['sections'] as List?)?.toSet() ?? {};

    final updatedSections = {...existingSections, ...newSections}.toList();

    await client
        .from('faculty_profiles')
        .update({'sections': updatedSections})
        .eq('id', teacherId);

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Classes mapped successfully')),
    );

    Navigator.pop(context);
  }

  // ================= YEAR SELECTOR UI =================

  Widget _yearSelector() {
    Widget buildYearTile(int year) {
      return Card(
        elevation: 2,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 14,
          ),
          leading: const Icon(Icons.school, size: 28, color: Colors.blue),
          title: Text(
            "$year${_suffix(year)} Year Classes",
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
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
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        buildYearTile(1),
        buildYearTile(2),
        buildYearTile(3),
        buildYearTile(4),
        const SizedBox(height: 20),
      ],
    );
  }

  // ================= CLASS LIST UI =================

  Widget _classList() {
    if (_filteredClasses.isEmpty) {
      return const Center(
        child: Text(
          'No classes available for this year',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _filteredClasses.length,
            itemBuilder: (context, index) {
              final c = _filteredClasses[index];
              final id = c['id'] as String;

              final displayName = "${c['department']}_${c['section']}";

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: CheckboxListTile(
                  value: _selectedClassIds.contains(id),
                  title: Text(
                    displayName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onChanged: (v) {
                    setState(() {
                      v == true
                          ? _selectedClassIds.add(id)
                          : _selectedClassIds.remove(id);
                    });
                  },
                ),
              );
            },
          ),
        ),

        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.link),
              label: const Text('MAP SELECTED CLASSES'),
              onPressed: _mapSelectedClasses,
            ),
          ),
        ),
      ],
    );
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Map Classes')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _allClasses.isEmpty
          ? const Center(
              child: Text(
                'All classes are already mapped',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            )
          : _selectedYear == null
          ? _yearSelector()
          : _classList(),
    );
  }
}
