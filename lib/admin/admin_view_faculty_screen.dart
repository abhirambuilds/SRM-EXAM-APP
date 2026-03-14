import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_faculty_detail_screen.dart';

class AdminViewFacultyScreen extends StatefulWidget {
  const AdminViewFacultyScreen({super.key});

  @override
  State<AdminViewFacultyScreen> createState() =>
      _AdminViewFacultyScreenState();
}

class _AdminViewFacultyScreenState extends State<AdminViewFacultyScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _faculties = [];

  @override
  void initState() {
    super.initState();
    _loadFaculties();
  }

  Future<void> _loadFaculties() async {
    try {
      final client = Supabase.instance.client;

      // 1️⃣ Fetch FULL faculty profiles
      final profiles = await client
          .from('profiles')
          .select(
            'id, name, srm_mail, employee_id, department, contact, is_active',
          )
          .eq('role', 'faculty')
          .order('name');

      // 2️⃣ Fetch faculty sections
      final facultyExtra =
          await client.from('faculty_profiles').select('id, sections');

      // 3️⃣ Build section map
      final Map<String, List<String>> sectionMap = {
        for (final f in facultyExtra)
          f['id'] as String:
              List<String>.from(f['sections'] ?? []),
      };

      // 4️⃣ Merge profile + sections
      final merged = profiles.map<Map<String, dynamic>>((p) {
        final id = p['id'] as String;
        return {
          ...Map<String, dynamic>.from(p),
          'sections': sectionMap[id] ?? <String>[],
        };
      }).toList();

      if (!mounted) return;

      setState(() {
        _faculties = merged;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load faculty: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Faculties')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _faculties.isEmpty
              ? const Center(child: Text('No faculty found'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _faculties.length,
                  itemBuilder: (context, index) {
                    final f = _faculties[index];

                    final name = f['name'] ?? '-';
                    final mail = f['srm_mail'] ?? '-';
                    final isActive = f['is_active'] == true;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        title: Text(
                          name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(mail),
                        trailing: Icon(
                          isActive
                              ? Icons.check_circle
                              : Icons.block,
                          color:
                              isActive ? Colors.green : Colors.red,
                        ),
                        onTap: () async {
                          final changed =
                              await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  AdminFacultyDetailScreen(
                                faculty: f,
                              ),
                            ),
                          );

                          // 🔁 Refresh list ONLY if changed
                          if (changed == true && mounted) {
                            setState(() => _loading = true);
                            await _loadFaculties();
                          }
                        },
                      ),
                    );
                  },
                ),
    );
  }
}
