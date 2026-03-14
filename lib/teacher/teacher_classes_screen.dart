import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TeacherClassesScreen extends StatefulWidget {
  const TeacherClassesScreen({super.key});

  @override
  State<TeacherClassesScreen> createState() => _TeacherClassesScreenState();
}

class _TeacherClassesScreenState extends State<TeacherClassesScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _classes = [];

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  Future<void> _loadClasses() async {
    final client = Supabase.instance.client;
    final teacherId = client.auth.currentUser!.id;

    // 1️⃣ Get mapped class IDs
    final mapRes = await client
        .from('teacher_class_map')
        .select('class_id')
        .eq('teacher_id', teacherId);

    if (mapRes.isEmpty) {
      setState(() {
        _classes = [];
        _loading = false;
      });
      return;
    }

    final classIds = mapRes.map((e) => e['class_id']).toList();

    // 2️⃣ Fetch class details
    final classRes = await client
        .from('classes')
        .select()
        .inFilter('id', classIds)
        .order('name');

    setState(() {
      _classes = List<Map<String, dynamic>>.from(classRes);
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Classes')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _classes.isEmpty
          ? const Center(
              child: Text(
                'No classes mapped yet',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _classes.length,
              itemBuilder: (context, index) {
                final c = _classes[index];

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    title: Text(
                      '${c['name']} - ${c['section']}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text('Course: ${c['course_name']}'),
                        Text('Classroom: ${c['classroom']}'),
                      ],
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () {
                      // NEXT STAGE: Student list screen
                    },
                  ),
                );
              },
            ),
    );
  }
}
