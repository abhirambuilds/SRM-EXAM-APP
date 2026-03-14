import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:examapp/admin/AdminEditFacultyScreen.dart';
class AdminFacultyDetailScreen extends StatefulWidget {
  final Map<String, dynamic> faculty;

  const AdminFacultyDetailScreen({super.key, required this.faculty});

  @override
  State<AdminFacultyDetailScreen> createState() =>
      _AdminFacultyDetailScreenState();
}

class _AdminFacultyDetailScreenState extends State<AdminFacultyDetailScreen> {
  late final String facultyId;

  @override
  void initState() {
    super.initState();
    facultyId = widget.faculty['id'] as String;
  }

  // ================= DELETE FACULTY =================

  Future<void> _deleteFaculty() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Faculty'),
        content: const Text(
          'This will permanently delete the faculty account.\n'
          '• Auth login will be removed\n'
          '• Profile & mappings will be deleted\n\n'
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('DELETE', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final response = await Supabase.instance.client.functions.invoke(
        'delete_faculty',
        body: {'facultyId': facultyId},
      );

      if (!mounted) return;

      final data = response.data as Map<String, dynamic>?;

      if (data == null || data['success'] != true) {
        final msg = data?['error'] ?? 'Failed to delete faculty';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Faculty deleted successfully')),
      );

      Navigator.pop(context, true); // notify list to refresh
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    final faculty = widget.faculty;

    final name = faculty['name'] ?? '-';
    final email = faculty['srm_mail'] ?? '-';
    final dept = faculty['department'] ?? '-';
    final contact = faculty['contact'] ?? '-';
    final isActive = faculty['is_active'] == true;

    final List sectionsList = (faculty['sections'] as List?) ?? [];
    final sections = sectionsList.isEmpty ? '-' : sectionsList.join(', ');

    return Scaffold(
      appBar: AppBar(title: const Text('Faculty Details')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _row('Name', name),
            _row('SRM Mail', email),
            _row('Department', dept),
            _row('Contact', contact),
            _row('Sections', sections),
            _row('Status', isActive ? 'ACTIVE' : 'DISABLED'),

            const Spacer(),

            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.edit),
                    label: const Text('EDIT'),
                    onPressed: () async {
                      final updated = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              AdminEditFacultyScreen(faculty: widget.faculty),
                        ),
                      );

                      // if edited, reload details screen
                      if (updated == true && mounted) {
                        Navigator.pop(context, true);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                    ),
                    icon: const Icon(Icons.delete),
                    label: const Text('DELETE'),
                    onPressed: _deleteFaculty,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(value),
        ],
      ),
    );
  }
}
