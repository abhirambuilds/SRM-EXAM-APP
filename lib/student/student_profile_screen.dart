import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import '../auth/role_selection_screen.dart';

class StudentProfileScreen extends StatefulWidget {
  const StudentProfileScreen({super.key});

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  bool _loading = true;
  bool _processing = false;

  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _class;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  // ================= PROFILE PIC =================

  Future<void> _changeProfilePic() async {
    if (_processing) return;
    _processing = true;

    try {
      final picker = ImagePicker();
      final image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
      );

      if (image == null) {
        _processing = false;
        return;
      }

      final file = File(image.path);
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      final filePath = 'students/${user.id}.jpg';
      final storage = Supabase.instance.client.storage;

      await storage.from('profile_pics').upload(
            filePath,
            file,
            fileOptions: const FileOptions(upsert: true),
          );

      final publicUrl = storage.from('profile_pics').getPublicUrl(filePath);

      await Supabase.instance.client
          .from('profiles')
          .update({'avatar_url': publicUrl})
          .eq('id', user.id);

      await _loadProfile();
    } catch (_) {
      // ❌ No internal error shown
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to update profile picture'),
          ),
        );
      }
    } finally {
      _processing = false;
    }
  }

  // ================= LOAD PROFILE =================

  Future<void> _loadProfile() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      final profile = await client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .single();

      if (profile['role'] != 'student') {
        throw Exception();
      }

      Map<String, dynamic>? classData;
      if (profile['class_id'] != null) {
        classData = await client
            .from('classes')
            .select('name, section')
            .eq('id', profile['class_id'])
            .single();
      }

      if (!mounted) return;
      setState(() {
        _profile = profile;
        _class = classData;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to load profile')),
      );
    }
  }

  // ================= EDIT NAME =================

  Future<void> _editName() async {
    final controller = TextEditingController(text: _profile?['name'] ?? '');

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Edit Name'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Full Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final newName = controller.text.trim();
    if (newName.isEmpty) return;

    try {
      await Supabase.instance.client
          .from('profiles')
          .update({'name': newName})
          .eq('id', Supabase.instance.client.auth.currentUser!.id);

      await _loadProfile();
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to update name')),
      );
    }
  }

  // ================= CHANGE PASSWORD =================

  Future<void> _changePassword() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Change Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: currentCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Current Password'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: newCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'New Password'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmCtrl,
              obscureText: true,
              decoration:
                  const InputDecoration(labelText: 'Confirm Password'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Update'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    if (newCtrl.text != confirmCtrl.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Passwords do not match')),
      );
      return;
    }

    try {
      final client = Supabase.instance.client;
      final email = client.auth.currentUser!.email!;

      await client.auth.signInWithPassword(
        email: email,
        password: currentCtrl.text,
      );

      await client.auth.updateUser(
        UserAttributes(password: newCtrl.text),
      );

      await client.auth.signOut();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password updated. Please login again'),
        ),
      );

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const RoleSelectionScreen()),
        (_) => false,
      );
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password update failed')),
      );
    }
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final p = _profile!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Profile'),
        actions: [
          IconButton(icon: const Icon(Icons.edit), onPressed: _editName),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _changeProfilePic,
                  child: CircleAvatar(
                    radius: 48,
                    backgroundImage: p['avatar_url'] != null
                        ? NetworkImage(p['avatar_url'])
                        : null,
                    child: p['avatar_url'] == null
                        ? const Icon(Icons.person, size: 48)
                        : null,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Tap to change profile picture',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                Text(
                  p['name'],
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  p['reg_no'] ?? '',
                  style: const TextStyle(color: Colors.grey),
                ),
              ],
            ),
          ),

          const SizedBox(height: 32),

          _tile('SRM Mail', p['srm_mail']),
          _tile('Department', p['department'] ?? '-'),
          _tile('Year', p['year']?.toString() ?? '-'),
          _tile('Semester', p['semester']?.toString() ?? '-'),
          _tile(
            'Class',
            _class == null
                ? '-'
                : '${_class!['name']} • ${_class!['section']}',
          ),

          const SizedBox(height: 24),

          ElevatedButton.icon(
            icon: const Icon(Icons.lock),
            label: const Text('Change Password'),
            onPressed: _changePassword,
          ),
        ],
      ),
    );
  }

  Widget _tile(String title, String value) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        title: Text(title),
        subtitle: Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
