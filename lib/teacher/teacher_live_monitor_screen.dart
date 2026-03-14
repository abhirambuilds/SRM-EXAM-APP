import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TeacherLiveMonitorScreen extends StatefulWidget {
  final String examId;
  final String classId;
  final String examTitle;

  const TeacherLiveMonitorScreen({
    super.key,
    required this.examId,
    required this.classId,
    required this.examTitle,
  });

  @override
  State<TeacherLiveMonitorScreen> createState() =>
      _TeacherLiveMonitorScreenState();
}

class _TeacherLiveMonitorScreenState extends State<TeacherLiveMonitorScreen> {
  bool _loading = true;
  bool _polling = false;
  bool _errorShown = false;
  bool _cameraEnabled = false;
  bool get _safe => mounted && !_disposed;

  bool _disposed = false;

  Timer? _timer;

  List<Map<String, dynamic>> _students = [];

  final Set<String> _writing = {};
  final Set<String> _blocked = {};
  final Set<String> _submitted = {};
  Timer? _imageRefreshTimer;

  // ================= INIT =================

  @override
  void initState() {
    super.initState();
    _authorizeAndStart();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _imageRefreshTimer?.cancel();
    super.dispose();
  }

  // ================= AUTH =================

  Future<void> _authorizeAndStart() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    final map = await client
        .from('teacher_class_map')
        .select('id')
        .eq('teacher_id', user.id)
        .eq('class_id', widget.classId);

    if (map.isEmpty) {
      if (!_disposed && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Unauthorized access')));
        Navigator.pop(context);
      }
      return;
    }

    await _poll();

    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  // ================= POLLING =================
  Future<void> _poll() async {
  if (_polling || _disposed) return;
  _polling = true;

  try {
    final client = Supabase.instance.client;

    // 1️⃣ Check exam status
    final exam = await client
        .from('exams')
        .select('is_stopped, enable_camera_monitoring')
        .eq('id', widget.examId)
        .maybeSingle();

    _cameraEnabled = exam?['enable_camera_monitoring'] == true;

    if (exam == null || exam['is_stopped'] == true) {
      _timer?.cancel();
      if (_safe) Navigator.pop(context);
      return;
    }

    // 2️⃣ Get ALL enrolled students (elective + normal)
    final mapRows = await client
        .from('student_class_map')
        .select('student_id')
        .eq('class_id', widget.classId);

    final studentIds = mapRows.map((e) => e['student_id'] as String).toList();

    if (studentIds.isEmpty) {
      if (_safe) {
        setState(() {
          _students = [];
          _loading = false;
        });
      }
      _polling = false;
      return;
    }

    // 3️⃣ Load profiles
    final students = await client
        .from('profiles')
        .select('id, reg_no, name')
        .inFilter('id', studentIds)
        .eq('is_active', true)
        .order('reg_no');

    // 4️⃣ Load live states
    final sessions = await client
        .from('exam_sessions')
        .select('student_id')
        .eq('exam_id', widget.examId);

    final blocks = await client
        .from('exam_blocks')
        .select('student_id')
        .eq('exam_id', widget.examId);

    final subs = await client
        .from('submissions')
        .select('student_id')
        .eq('exam_id', widget.examId);

    _writing
      ..clear()
      ..addAll(sessions.map((s) => s['student_id'] as String));

    _blocked
      ..clear()
      ..addAll(blocks.map((b) => b['student_id'] as String));

    _submitted
      ..clear()
      ..addAll(subs.map((s) => s['student_id'] as String));

    if (_safe) {
      setState(() {
        _students = List<Map<String, dynamic>>.from(students);
        _loading = false;
      });
    }
  } catch (_) {
    if (!_errorShown && _safe) {
      _errorShown = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Live monitor connection issue')),
      );
    }
  } finally {
    _polling = false;
  }
}



  // Safe helper: handle multiple return types of getPublicUrl
  String _normalizePublicUrl(dynamic res) {
    if (res == null) return '';
    if (res is String) return res;
    try {
      // Map-like (JSON) response
      if (res is Map && res['publicUrl'] is String) {
        return res['publicUrl'] as String;
      }
    } catch (_) {}
    try {
      // Some SDKs return an object with a publicUrl getter
      final dyn = res as dynamic;
      final val = dyn.publicUrl;
      if (val is String) return val;
    } catch (_) {}
    // fallback to string form
    return res.toString();
  }

  void _showStudentSnapshot(String studentId) {
    final client = Supabase.instance.client;

    String imageUrl() {
      final path = '${widget.examId}/$studentId.jpg';
      final res = client.storage.from('exam_snapshots').getPublicUrl(path);
      final baseUrl = _normalizePublicUrl(res);
      // cache-bust
      return '$baseUrl?ts=${DateTime.now().millisecondsSinceEpoch}';
    }

    // Ensure any existing timer is cancelled before opening
    _imageRefreshTimer?.cancel();
    _imageRefreshTimer = null;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        // single timer for the dialog; use dialogContext to force rebuild
        _imageRefreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
          if (!mounted) return;
          try {
            (dialogContext as Element).markNeedsBuild();
          } catch (_) {}
        });

        return AlertDialog(
          title: const Text('Live Camera Snapshot'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Use a constrained sized box to avoid layout overflow
              SizedBox(
                height: 280,
                child: Image.network(
                  imageUrl(),
                  height: 280,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'No image available yet',
                        textAlign: TextAlign.center,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Auto-refreshes every 10 seconds',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                _imageRefreshTimer?.cancel();
                _imageRefreshTimer = null;
                Navigator.pop(context);
              },
              child: const Text('Close'),
            ),
          ],
        );
      },
    ).then((_) {
      // make sure timer is cleared when dialog closes
      _imageRefreshTimer?.cancel();
      _imageRefreshTimer = null;
    });
  }

  // ================= BLOCK =================

  Future<void> _blockStudent(String studentId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Block Student'),
        content: const Text(
          'Student will be immediately removed from the exam.\n\n'
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('BLOCK'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final client = Supabase.instance.client;

    await client.from('exam_blocks').upsert({
      'exam_id': widget.examId,
      'student_id': studentId,
      'blocked_at': DateTime.now().toUtc().toIso8601String(),
    });

    await client
        .from('exam_sessions')
        .delete()
        .eq('exam_id', widget.examId)
        .eq('student_id', studentId);

    await _poll();
  }

  //-------------------UNBLOCK--------------------------
  Future<void> _unblockStudent(String studentId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Unblock Student'),
        content: const Text('Student will be allowed to enter the exam again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('UNBLOCK'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final client = Supabase.instance.client;

    await client
        .from('exam_blocks')
        .delete()
        .eq('exam_id', widget.examId)
        .eq('student_id', studentId);

    await _poll();
  }

  // ================= STATUS =================

  String _status(String id) {
    if (_blocked.contains(id)) return 'Blocked';
    if (_submitted.contains(id)) return 'Submitted';
    if (_writing.contains(id)) return 'Writing';
    return 'Not Started';
  }

  Color _color(String s) {
    switch (s) {
      case 'Blocked':
        return Colors.red;
      case 'Submitted':
        return Colors.green;
      case 'Writing':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Live Exam Monitor')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _students.isEmpty
          ? const Center(child: Text('No students found'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  widget.examTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                ..._students.map((s) {
                  final status = _status(s['id']);
                  final canBlock =
                      status == 'Writing' || status == 'Not Started';
                  final canView = status == 'Writing' && _cameraEnabled;

                  return Card(
                    child: ListTile(
                      title: Text('${s['reg_no']} • ${s['name']}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Chip(
                            label: Text(
                              status,
                              style: const TextStyle(color: Colors.white),
                            ),
                            backgroundColor: _color(status),
                          ),
                          if (canView)
                            IconButton(
                              icon: const Icon(
                                Icons.visibility,
                                color: Colors.blue,
                              ),
                              onPressed: () => _showStudentSnapshot(s['id']),
                            ),
                          if (status == 'Blocked')
                            IconButton(
                              icon: const Icon(
                                Icons.lock_open,
                                color: Colors.green,
                              ),
                              onPressed: () => _unblockStudent(s['id']),
                            )
                          else if (canBlock)
                            IconButton(
                              icon: const Icon(Icons.block, color: Colors.red),
                              onPressed: () => _blockStudent(s['id']),
                            ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
    );
  }
}
