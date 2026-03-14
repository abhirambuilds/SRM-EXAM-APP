import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminAddFacultyScreen extends StatefulWidget {
  const AdminAddFacultyScreen({super.key});

  @override
  State<AdminAddFacultyScreen> createState() => _AdminAddFacultyScreenState();
}

class _AdminAddFacultyScreenState extends State<AdminAddFacultyScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  // Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _employeeIdController = TextEditingController();
  final TextEditingController _departmentController = TextEditingController();
  final TextEditingController _srmMailController = TextEditingController();
  final TextEditingController _contactController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  // Sections / Classes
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

  @override
  void dispose() {
    _nameController.dispose();
    _employeeIdController.dispose();
    _departmentController.dispose();
    _srmMailController.dispose();
    _contactController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ================= CREATE FACULTY =================

  Future<void> _createFaculty() async {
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
        'create_faculty',
        body: {
          'name': _nameController.text.trim(),
          'employee_id': _employeeIdController.text.trim(),
          'department': _departmentController.text.trim(),
          'email': _srmMailController.text.trim(),
          'password': _passwordController.text.trim(),
          'contact': _contactController.text.trim(),
          'sections': _selectedSections.toList(),
        },
      );

      if (!mounted) return;

      // 🔐 STRICT SUCCESS VALIDATION
      final data = res.data;

      if (data == null || data is! Map || data['success'] != true) {
        final message =
            (data is Map && data['error'] != null)
                ? data['error'].toString()
                : 'Faculty creation failed';
        throw message;
      }

      // ✅ SUCCESS
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Faculty created successfully')),
      );

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceAll('Exception: ', ''),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ================= UI HELPERS =================

  Widget _buildField(
    TextEditingController controller,
    String label, {
    bool obscure = false,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        obscureText: obscure,
        validator:
            validator ??
            (v) => v == null || v.trim().isEmpty ? 'Required' : null,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _buildSectionSelector() {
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
          children: _allSections.map((section) {
            return FilterChip(
              label: Text(section),
              selected: _selectedSections.contains(section),
              onSelected: (v) {
                setState(() {
                  v
                      ? _selectedSections.add(section)
                      : _selectedSections.remove(section);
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
      appBar: AppBar(title: const Text('Add Faculty')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              _buildField(_nameController, 'Faculty Name'),

              _buildField(
                _employeeIdController,
                'Employee ID',
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Employee ID required'
                    : null,
              ),

              _buildField(_departmentController, 'Department'),

              _buildField(
                _srmMailController,
                'SRM Mail ID',
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Required';
                  if (!v.endsWith('@srmist.edu.in')) {
                    return 'Enter valid SRM mail (name@srmist.edu.in)';
                  }
                  return null;
                },
              ),

              _buildField(_contactController, 'Contact Number'),

              _buildField(_passwordController, 'Password', obscure: true),

              _buildSectionSelector(),

              const SizedBox(height: 8),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _loading ? null : _createFaculty,
                  child: _loading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('CREATE FACULTY'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
