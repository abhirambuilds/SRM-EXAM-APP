import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_students_list_screen.dart';

class AdminStudentSectionsScreen extends StatefulWidget {
  const AdminStudentSectionsScreen({super.key});

  @override
  State<AdminStudentSectionsScreen> createState() =>
      _AdminStudentSectionsScreenState();
}

class _AdminStudentSectionsScreenState
    extends State<AdminStudentSectionsScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _classes = [];

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  // ================= LOAD CLASSES =================

  Future<void> _loadClasses() async {
    try {
      final client = Supabase.instance.client;

      final res = await client
          .from('classes')
          .select('id, department, year, section')
          .order('department')
          .order('year')
          .order('section');

      if (!mounted) return;

      setState(() {
        _classes = List<Map<String, dynamic>>.from(res);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to load classes: $e')));
    }
  }

  String _yearText(int year) {
    switch (year) {
      case 1:
        return "1st Year";
      case 2:
        return "2nd Year";
      case 3:
        return "3rd Year";
      case 4:
        return "4th Year";
      default:
        return "$year Year";
    }
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Student Classes')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _classes.isEmpty
          ? const Center(
              child: Text(
                'No classes found',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _classes.length,
              itemBuilder: (context, index) {
                final c = _classes[index];

                final String classId = c['id'];
                final String department = c['department'] ?? 'Dept';
                final int year = c['year'] ?? 0;
                final String section = c['section'] ?? '-';

                final String className =
                    "$department - ${_yearText(year)} - $section";

                return Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: const Icon(Icons.group),
                    title: Text(
                      className,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text('Class Section $section'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AdminStudentsListScreen(
                            classId: classId,
                            className: className,
                            section: section,
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
    );
  }
}
