import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';

class AdminEditFacultyScreen extends StatefulWidget {
  final Map<String, dynamic> faculty;

  const AdminEditFacultyScreen({super.key, required this.faculty});

  @override
  State<AdminEditFacultyScreen> createState() => _AdminEditFacultyScreenState();
}

class _AdminEditFacultyScreenState extends State<AdminEditFacultyScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _employeeIdController;
  late final TextEditingController _departmentController;
  late final TextEditingController _contactController;
  final TextEditingController _passwordController = TextEditingController();

  final List<String> _allSections = [
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'A2',
    'B2',
    'C2',
    'D2',
    'E2',
    'F2',
    'G2',
  ];

  final Set<String> _selectedSections = {};
  bool _loading = false;

  late final String facultyId;

  @override
  void initState() {
    super.initState();

    facultyId = widget.faculty['id'] as String;

    _nameController = TextEditingController(text: widget.faculty['name'] ?? '');
    _employeeIdController = TextEditingController(
      text: widget.faculty['employee_id'] ?? '',
    );
    _departmentController = TextEditingController(
      text: widget.faculty['department'] ?? '',
    );
    _contactController = TextEditingController(
      text: widget.faculty['contact'] ?? '',
    );

    final rawSections = widget.faculty['sections'];

    if (rawSections is List) {
      _selectedSections.addAll(rawSections.map((e) => e.toString()));
    } else if (rawSections is String && rawSections.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawSections);
        if (decoded is List) {
          _selectedSections.addAll(decoded.map((e) => e.toString()));
        }
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _employeeIdController.dispose();
    _departmentController.dispose();
    _contactController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ================= UPDATE FACULTY =================

  Future<void> _updateFaculty() async {
    if (_loading) return;

    if (!_formKey.currentState!.validate()) return;

    if (_selectedSections.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one class/section')),
      );
      return;
    }

    setState(() => _loading = true);

    try {
      final res = await Supabase.instance.client.functions.invoke(
        'update_faculty',
        body: {
          'facultyId': facultyId,
          'name': _nameController.text.trim(),
          'employee_id': _employeeIdController.text.trim(),
          'department': _departmentController.text.trim(),
          'contact': _contactController.text.trim(),
          'sections': _selectedSections.toList(),
          if (_passwordController.text.trim().isNotEmpty)
            'password': _passwordController.text.trim(),
        },
      );

      if (!mounted) return;
      dynamic data = res.data;

      if (data is String) {
        data = jsonDecode(data);
      }

      if (data == null || data is! Map || data['success'] != true) {
        final message = (data is Map && data['error'] != null)
            ? data['error'].toString()
            : 'Faculty update failed';
        throw message;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Faculty updated successfully')),
      );

      Navigator.pop(context, true); // 🔁 notify previous screen
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ================= UI HELPERS =================

  Widget _field(
    TextEditingController controller,
    String label, {
    bool obscure = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        obscureText: obscure,
        validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _sectionSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Classes / Sections',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _allSections.map((s) {
            return FilterChip(
              label: Text(s),
              selected: _selectedSections.contains(s),
              onSelected: (v) {
                setState(() {
                  v ? _selectedSections.add(s) : _selectedSections.remove(s);
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  // ================= BUILD =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Faculty')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              _field(_nameController, 'Faculty Name'),
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: TextFormField(
                  controller: _employeeIdController,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    if (v.contains(' ')) return 'No spaces allowed';
                    return null;
                  },
                  decoration: const InputDecoration(
                    labelText: 'Employee ID',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),

              _field(_departmentController, 'Department'),
              _field(_contactController, 'Contact Number'),

              // OPTIONAL password
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: TextFormField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New Password (leave empty to keep unchanged)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),

              _sectionSelector(),

              const SizedBox(height: 8),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _loading ? null : _updateFaculty,
                  child: _loading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('SAVE CHANGES'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
