import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../exam/exam_model.dart';
import '../exam/question_model.dart';
import 'student_dashboard_screen.dart';

class StudentExamScreen extends StatefulWidget {
  final Exam exam;
  const StudentExamScreen({super.key, required this.exam});

  @override
  State<StudentExamScreen> createState() => _StudentExamScreenState();
}

class _StudentExamScreenState extends State<StudentExamScreen>
    with WidgetsBindingObserver {
  Timer? _examTimer;
  Timer? _controlTimer;
  Timer? _blockTimer;
  DateTime? _iosBackgroundTime;

  Timer? _networkTimer;

  DateTime? _offlineSince;

  StreamSubscription? _screenshotSub;

  String? _studentName;
  String? _regNo;
  bool _isRequestingPermission = false;
  bool loading = true;
  bool exited = false;
  bool _submitting = false;
  bool _allowAppSwitchDetection = false;
  bool _examStarted = false; // becomes true only after student taps Start
  int remainingSeconds = 0;
  int currentIndex = 0;

  DateTime? _startUtc;
  int _durationMinutes = 0;

  /// answers keyed by QUESTION ID
  final Map<String, Set<int>> answers = {};

  final List<Question> questions = [];
  late List<int> _questionOrder;

  static const EventChannel _screenshotChannel = EventChannel(
    'screenshot_events',
  );

  // Android MethodChannel for security events from MainActivity.kt
  static const MethodChannel _androidSecurityChannel = MethodChannel(
    'exam_security',
  );

  // ================= SECURITY COUNTERS =================

  int _screenshotCount = 0;
  int _appSwitchCount = 0;
  bool _warningVisible = false;
  // Flag to prevent duplicate split-screen handling in build()
  bool _splitDetected = false;

  // ================= CAMERA MONITORING STATE =================
  bool _cameraEnabled = false; // from exam flag (DB)
  CameraController? _cameraController;

  // split timers: capture vs failure
  Timer? _cameraCaptureTimer;
  Timer? _cameraFailureTimer;

  bool _cameraInitialized = false;
  DateTime? _cameraFailureSince;

  // capture lock to prevent overlapping takePicture calls
  bool _capturing = false;

  // Supabase storage bucket name (create this in Supabase)
  static const String _snapshotBucket = 'exam_snapshots';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this); // 🔥 REQUIRED
    WidgetsBinding.instance.addPostFrameCallback((_) => _initExam());
  }

  // ================= EXAM INIT =================

  /// FLUTTER-LEVEL split-screen detection (safer heuristic)
  bool _isInSplitScreen(BuildContext context) {
    final mq = MediaQuery.of(context);
    // Compare available height to the shortest side to avoid keyboard / inset false positives.
    return mq.size.height < mq.size.shortestSide * 0.85;
  }

  Future<void> _initExam() async {
    final res = await Supabase.instance.client
        .from('exams')
        .select(
          'start_time, duration_minutes, is_stopped, is_deleted, enable_camera_monitoring',
        )
        .eq('id', widget.exam.id)
        .single();

    final start = DateTime.parse(res['start_time']).toUtc();
    final end = start.add(Duration(minutes: res['duration_minutes']));
    final now = DateTime.now().toUtc();

    if (res['is_deleted'] == true || res['is_stopped'] == true) {
      await _submitAndExit(reason: 'teacher_stop');
      return;
    }

    if (now.isBefore(start)) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Exam has not started yet')));
      Navigator.pop(context);
      return;
    }
    if (now.isAfter(end)) {
      await _submitAndExit(reason: 'time_over');
      return;
    }

    try {
      _cameraEnabled = res['enable_camera_monitoring'] == true;

      await _loadTiming();
      await _loadQuestions();
      _shuffleQuestions();
      await _loadStudentInfo();

      if (!mounted) return;
      setState(() {
        loading = false;
      });
    } catch (_) {
      await _submitAndExit(reason: 'teacher_stop');
    }
  }

  // ================= CAMERA UTILITIES =================

  Future<void> _startCameraMonitoring() async {
    if (!mounted || exited || _cameraController != null) return;

    try {
      final cams = await availableCameras();

      CameraDescription? front;
      for (final c in cams) {
        if (c.lensDirection == CameraLensDirection.front) {
          front = c;
          break;
        }
      }
      front ??= cams.isNotEmpty ? cams.first : null;

      if (front == null) {
        _cameraFailureSince ??= DateTime.now();
        _startCameraFailureWatcher();
        return;
      }

      _cameraController = CameraController(
        front,
        ResolutionPreset.low,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await _cameraController!.initialize();
      _cameraInitialized = true;
      _cameraFailureSince = null;

      // periodic capture (separate timer)
      _cameraCaptureTimer?.cancel();
      // Decide capture interval based on platform
      final Duration captureInterval = Platform.isIOS
          ? const Duration(seconds: 30) // 🍎 iPhone
          : const Duration(seconds: 10); // 🤖 Android

      // periodic capture
      _cameraCaptureTimer?.cancel();
      _cameraCaptureTimer = Timer.periodic(
        captureInterval,
        (_) => _captureAndUpload(),
      );

      _captureAndUpload();
    } catch (e) {
      _cameraFailureSince ??= DateTime.now();
      _startCameraFailureWatcher();
    }
  }

  void _startCameraFailureWatcher() {
    // Ensure capture timer is NOT cancelled; watchdog is separate
    _cameraFailureSince ??= DateTime.now();

    _cameraFailureTimer?.cancel();
    _cameraFailureTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (_cameraFailureSince == null) return;
      final diff = DateTime.now().difference(_cameraFailureSince!).inSeconds;
      if (diff >= 90 && !exited) {
        await _submitAndExit(reason: 'camera_failed');
      }
    });
  }

  Future<void> _captureAndUpload() async {
    debugPrint('📸 capture tick ${DateTime.now()}');

    if (exited) return;
    if (_capturing) {
      debugPrint('📸 capture skipped: still capturing previous frame');
      return;
    }
    if (!_cameraInitialized || _cameraController == null) {
      // try to re-init once
      if (_cameraController == null) {
        try {
          await _startCameraMonitoring();
        } catch (_) {}
      }
      return;
    }

    _capturing = true;
    try {
      final xfile = await _cameraController!.takePicture();
      final bytes = await xfile.readAsBytes();

      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      final path = '${widget.exam.id}/${user.id}.jpg';
      final bucket = _snapshotBucket;

      final tmpDir = await getTemporaryDirectory();
      final tmpFile = File(
        '${tmpDir.path}/${widget.exam.id}_${user.id}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await tmpFile.writeAsBytes(bytes);

      await client.storage
          .from(bucket)
          .upload(
            path,
            tmpFile,
            fileOptions: const FileOptions(
              upsert: true,
              contentType: 'image/jpeg',
              cacheControl: 'no-cache',
            ),
          );

      debugPrint('✅ snapshot uploaded with UPSERT');

      // success -> clear failure timer start time
      _cameraFailureSince = null;
    } catch (e) {
      debugPrint('❌ capture/upload error: $e');
      _cameraFailureSince ??= DateTime.now();
      _startCameraFailureWatcher();
    } finally {
      _capturing = false;
    }
  }

  Future<void> _stopCameraMonitoring() async {
    try {
      _cameraCaptureTimer?.cancel();
      _cameraCaptureTimer = null;
      _cameraFailureTimer?.cancel();
      _cameraFailureTimer = null;

      if (_cameraController != null) {
        try {
          await _cameraController!.dispose();
        } catch (_) {}
      }
    } catch (_) {
      // ignore
    } finally {
      _cameraController = null;
      _cameraInitialized = false;
      _cameraFailureSince = null;
      _capturing = false;
    }
  }

  // ================= SECURITY HELPERS =================

  Future<void> _showSplitScreenPunishDialog() async {
    if (!mounted || exited) return;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return WillPopScope(
          onWillPop: () async => false,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text(
              'Security Violation Detected',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            content: const Text(
              'Split screen / multi-window usage is not allowed during the exam.\n\n'
              'Your exam will now be auto-submitted due to malpractice.',
              style: TextStyle(height: 1.4),
            ),
            actions: [
              ElevatedButton(
                onPressed: () {
                  Navigator.of(context).pop();
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showWarning(String msg) {
    if (_warningVisible || exited || !mounted) return;
    _warningVisible = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return WillPopScope(
          onWillPop: () async => false,
          child: Dialog(
            insetPadding: const EdgeInsets.all(24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: Colors.black,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.warning_rounded,
                    color: Colors.redAccent,
                    size: 72,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'EXAM SECURITY ALERT',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: Colors.redAccent,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    msg,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      color: Colors.white,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      Navigator.of(context).pop();
                      Future.delayed(const Duration(milliseconds: 300), () {
                        _warningVisible = false;
                      });
                    },
                    child: const Text(
                      'I UNDERSTAND',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleMalpractice(String type) async {
    if (exited) return;

    if (type == 'screenshot') {
      _screenshotCount++;

      if (_screenshotCount == 1) {
        _showWarning(
          'Screenshot detected. Next attempt will auto submit the exam.',
        );
        return;
      }

      if (_screenshotCount >= 2) {
        await _submitAndExit(reason: 'malpractice');
      }
    }

    if (type == 'app_switch') {
      _appSwitchCount++;

      if (_appSwitchCount < 3) {
        _showWarning(
          'App switching detected ($_appSwitchCount/3). '
          'Exam will auto submit on next switch.',
        );
        return;
      }

      if (_appSwitchCount >= 3) {
        await _submitAndExit(reason: 'malpractice');
      }
    }
  }

  // ================= ANDROID LISTENER =================
  void _startAndroidSecurityListener() {
    if (!Platform.isAndroid) return;

    _androidSecurityChannel.setMethodCallHandler((call) async {
      if (exited) return;
      if (!_examStarted) return;

      try {
        if (call.method == 'app_switch_detected') {
          if (_isRequestingPermission) return;
          await _handleMalpractice('app_switch');
        }

        if (call.method == 'split_screen_detected') {
          await _showSplitScreenPunishDialog();
          await _submitAndExit(reason: 'malpractice');
        }

        if (call.method == 'overlay_detected') {
          await _submitAndExit(reason: 'malpractice');
        }
      } catch (_) {}
    });
  }

  Future<void> _exitDueToBlockOnly() async {
    if (exited) return;
    exited = true;
    _allowAppSwitchDetection = false;

    _examTimer?.cancel();
    _controlTimer?.cancel();
    _blockTimer?.cancel();
    _networkTimer?.cancel();

    await _stopCameraMonitoring();
    await _removeSession();

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => const _ExamResultScreen(reason: 'blocked'),
      ),
      (_) => false,
    );
  }

  // ================= STUDENT INFO =================

  Future<void> _loadStudentInfo() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    final profile = await client
        .from('profiles')
        .select('name, reg_no')
        .eq('id', user.id)
        .single();

    if (!mounted) return;
    setState(() {
      _studentName = profile['name'];
      _regNo = profile['reg_no'];
    });
  }

  // ================= TIMING =================

  Future<void> _loadTiming() async {
    final res = await Supabase.instance.client
        .from('exams')
        .select('start_time, duration_minutes, is_deleted')
        .eq('id', widget.exam.id)
        .single();

    if (res['is_deleted'] == true) {
      await _submitAndExit(reason: 'teacher_stop');
      return;
    }

    _startUtc = DateTime.parse(res['start_time']).toUtc();
    _durationMinutes = res['duration_minutes'];

    final end = _startUtc!.add(Duration(minutes: _durationMinutes));
    remainingSeconds = end
        .difference(DateTime.now().toUtc())
        .inSeconds
        .clamp(0, 1 << 31);
  }

  // ================= NETWORK WATCH =================

  void _startNetworkWatcher() {
    _networkTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (exited) return;

      try {
        final HttpClient client = HttpClient();
        client.connectionTimeout = const Duration(seconds: 5);

        final Uri probeUri = Uri.parse('https://www.google.com/generate_204');
        final request = await client.getUrl(probeUri);
        final response = await request.close().timeout(
          const Duration(seconds: 5),
        );

        if (response.statusCode == 204) {
          _offlineSince = null;
          client.close(force: true);
          return;
        } else {
          client.close(force: true);
        }
      } catch (_) {}

      try {
        await Supabase.instance.client.from('profiles').select('id').limit(1);
        _offlineSince = null;
      } catch (_) {
        _offlineSince ??= DateTime.now();

        final diff = DateTime.now().difference(_offlineSince!).inSeconds;

        if (diff >= 180 && !exited) {
          await _submitAndExit(reason: 'network_lost');
        }
      }
    });
  }

  // ================= BLOCK =================

  Future<void> _checkBlocked() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    final block = await Supabase.instance.client
        .from('exam_blocks')
        .select()
        .eq('exam_id', widget.exam.id)
        .eq('student_id', user.id)
        .maybeSingle();

    if (block != null) {
      await _exitBlocked();
    }
  }

  void _startBlockWatcher() {
    _blockTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (exited) return;

      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      final block = await Supabase.instance.client
          .from('exam_blocks')
          .select('student_id')
          .eq('exam_id', widget.exam.id)
          .eq('student_id', user.id)
          .maybeSingle();

      if (block != null) {
        await _exitBlocked();
      }
    });
  }

  // ================= SESSION =================

  Future<void> _registerSession() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    await Supabase.instance.client.from('exam_sessions').insert({
      'exam_id': widget.exam.id,
      'student_id': user.id,
      'started_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> _removeSession() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    await Supabase.instance.client
        .from('exam_sessions')
        .delete()
        .eq('exam_id', widget.exam.id)
        .eq('student_id', user.id);
  }

  // ================= QUESTIONS =================

  Question _shuffleOptions(Question q) {
    final order = List.generate(q.options.length, (i) => i)..shuffle();
    return Question(
      id: q.id,
      text: q.text,
      imagePath: q.imagePath,
      type: q.type,
      optionOrder: order,
      marks: q.marks,
      options: order.map((i) => q.options[i]).toList(),
      correctAnswers: [
        for (int i = 0; i < order.length; i++)
          if (q.correctAnswers.contains(order[i])) i,
      ],
    );
  }

  Future<void> _loadQuestions() async {
    final res = await Supabase.instance.client
        .from('questions')
        .select()
        .eq('exam_id', widget.exam.id)
        .order('order_index');

    if (res.isEmpty) {
      await _submitAndExit(reason: 'teacher_stop');
      return;
    }

    for (final q in res) {
      final options = List<String>.from(q['options']);
      questions.add(
        _shuffleOptions(
          Question(
            id: q['id'],
            text: q['question_text'],
            imagePath: q['question_image'],
            options: List<String>.from(q['options']),
            correctAnswers: List<int>.from(q['correct_answers']),
            marks: q['marks'],
            type: q['question_type'] == 'single'
                ? QuestionType.single
                : QuestionType.multi,
            optionOrder: List.generate(options.length, (i) => i),
          ),
        ),
      );
    }
  }

  void _shuffleQuestions() {
    _questionOrder = List.generate(questions.length, (i) => i)..shuffle();
  }

  // ================= START (user action) =================

  Future<void> _beginExam() async {
    if (_examStarted || exited) return;

    final examRow = await Supabase.instance.client
        .from('exams')
        .select('start_time, duration_minutes, is_deleted, is_stopped')
        .eq('id', widget.exam.id)
        .single();

    final start = DateTime.parse(examRow['start_time']).toUtc();
    final end = start.add(Duration(minutes: examRow['duration_minutes']));
    final now = DateTime.now().toUtc();

    if (examRow['is_deleted'] == true || examRow['is_stopped'] == true) {
      await _submitAndExit(reason: 'teacher_stop');
      return;
    }

    if (now.isBefore(start)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Exam has not started yet')));
      return;
    }

    if (now.isAfter(end)) {
      await _submitAndExit(reason: 'time_over');
      return;
    }

    // If camera is enabled, request permission first
    if (_cameraEnabled && Platform.isAndroid) {
      try {
        // Tell Android to ignore onUserLeaveHint once (permission prompt flow)
        await _androidSecurityChannel.invokeMethod('ignore_next_leave');
      } catch (_) {
        // ignore if platform call fails
      }
    }

    if (_cameraEnabled) {
      _isRequestingPermission = true;

      if (Platform.isIOS) {
        try {
          // 🔥 THIS triggers the native iOS permission dialog
          await _startCameraMonitoring();

          // if camera failed to initialize, treat as denied
          if (!_cameraInitialized) {
            throw Exception('Camera not initialized');
          }
        } catch (_) {
          _cameraFailureSince ??= DateTime.now();
          _startCameraFailureWatcher();

          _isRequestingPermission = false;

          if (!mounted) return;
          await showDialog(
            context: context,
            barrierDismissible: false,
            builder: (_) => AlertDialog(
              title: const Text('Camera Permission Required'),
              content: const Text(
                'This exam requires front-camera monitoring. Please allow camera access in Settings. '
                'The exam will be auto-submitted after 90 seconds if permission is not granted.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
          return;
        }
      } else {
        // ANDROID path (your existing logic)
        final status = await Permission.camera.request();
        if (!status.isGranted) {
          _cameraFailureSince ??= DateTime.now();
          _startCameraFailureWatcher();
          _isRequestingPermission = false;
          return;
        }
      }

      _isRequestingPermission = false;
    }

    // 1) Register session
    await _registerSession();



    // 2) Start security listeners and timers
    _startAndroidSecurityListener();
    _startTimers();
    _startBlockWatcher();
    _startNetworkWatcher();
    _listenScreenshots();
    _allowAppSwitchDetection = true;

    // 3) Start camera monitoring if enabled & permission granted
    if (_cameraEnabled) {
      await _startCameraMonitoring();
    }

    if (!mounted) return;
    setState(() {
      _examStarted = true;
    });
  }

  // ================= TIMERS =================

  void _startTimers() {
    _examTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (remainingSeconds <= 0 && !exited) {
        _submitAndExit(reason: 'time_over');
      } else if (!exited) {
        setState(() => remainingSeconds--);
      }
    });

    _controlTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (exited) return;

      final exam = await Supabase.instance.client
          .from('exams')
          .select('is_stopped, is_deleted, duration_minutes, start_time')
          .eq('id', widget.exam.id)
          .maybeSingle();

      if (exam == null || exam['is_deleted'] == true) {
        await _handleTeacherStop();
        return;
      }

      // 🔥 HANDLE EXTENSION
      final newDuration = exam['duration_minutes'] as int;
      if (newDuration != _durationMinutes) {
        _durationMinutes = newDuration;
        _startUtc = DateTime.parse(exam['start_time']).toUtc();

        final newEnd = _startUtc!.add(Duration(minutes: _durationMinutes));
        final newRemaining = newEnd
            .difference(DateTime.now().toUtc())
            .inSeconds;

        if (newRemaining > remainingSeconds) {
          setState(() {
            remainingSeconds = newRemaining;
          });
        }
      }

      if (exam == null || exam['is_deleted'] == true) {
        await _handleTeacherStop();
        return;
      }

      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        await _handleTeacherStop();
        return;
      }

      final session = await Supabase.instance.client
          .from('exam_sessions')
          .select('student_id')
          .eq('exam_id', widget.exam.id)
          .eq('student_id', user.id)
          .maybeSingle();

      if (exam['is_stopped'] == true) {
        await _handleTeacherStop();
        return;
      }

      // 🔥 NEW: session missing → check if BLOCKED
      if (session == null) {
        final block = await Supabase.instance.client
            .from('exam_blocks')
            .select('student_id')
            .eq('exam_id', widget.exam.id)
            .eq('student_id', user.id)
            .maybeSingle();

        if (block != null) {
          await _exitBlocked(); // 🚫 NO submission
          return;
        }

        // true session loss (rare case)
        await _handleTeacherStop();
      }
    });
  }

  // ================= SCREENSHOT / APP SWITCH =================

  void _listenScreenshots() {
    if (!Platform.isIOS) return;

    _screenshotSub = _screenshotChannel.receiveBroadcastStream().listen((_) {
      _handleMalpractice('screenshot');
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (exited) return;

    // Only after exam truly starts
    if (!_examStarted || !_allowAppSwitchDetection) return;

    // Ignore permission dialogs
    if (_isRequestingPermission) return;

    // iOS & Android app switch detection
    if (state == AppLifecycleState.paused) {
      _handleMalpractice('app_switch');
    }
  }

  

  // ================= SUBMIT =================

  Future<void> _submitAndExit({required String reason}) async {
    if (exited || _submitting) return;
    _allowAppSwitchDetection = false;
    exited = true;
    _submitting = true;

    _examTimer?.cancel();
    _controlTimer?.cancel();
    _blockTimer?.cancel();
    _networkTimer?.cancel();

    // stop camera monitoring early
    await _stopCameraMonitoring();

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    int score = 0;

    for (final q in questions) {
      final sel = answers[q.id] ?? {};
      final correct = q.correctAnswers.toSet();
      if (sel.length == correct.length && sel.difference(correct).isEmpty) {
        score += q.marks;
      }
    }

    await Supabase.instance.client.from('submissions').insert({
      'exam_id': widget.exam.id,
      'student_id': user.id,
      'answers': {
        for (final q in questions)
          q.id!: {
            'selected': answers[q.id]?.toList() ?? [],
            'order': q.optionOrder,
          },
      },
      'score': score,
      'is_auto_submitted': reason != 'normal',
      'auto_submit_reason': reason,
      'submitted_at': DateTime.now().toUtc().toIso8601String(),
    });

    await _removeSession();

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => _ExamResultScreen(reason: reason)),
      (_) => false,
    );
  }

  Future<void> _exitBlocked() async {
    if (exited) return;
    _allowAppSwitchDetection = false;
    exited = true;

    _examTimer?.cancel();
    _controlTimer?.cancel();
    _blockTimer?.cancel();
    _networkTimer?.cancel();

    // stop camera monitoring early
    await _stopCameraMonitoring();

    await _removeSession();

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => const _ExamResultScreen(reason: 'blocked'),
      ),
      (_) => false,
    );
  }

  Future<void> _handleTeacherStop() async {
    if (exited) return;
    await _submitAndExit(reason: 'teacher_stop');
  }

  // ================= UI =================

  bool get _answeredCurrent {
    final q = questions[_questionOrder[currentIndex]];
    return answers[q.id]?.isNotEmpty == true;
  }

  String _fmt(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    // 🔥 FLUTTER-LEVEL SPLIT SCREEN DETECTION (WORKS ON MOST PHONES)
    if (!loading && !exited && !_splitDetected && Platform.isAndroid) {
      final isSplit = _isInSplitScreen(context);
      if (isSplit) {
        _splitDetected = true;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!exited) {
            await _showSplitScreenPunishDialog();
            await _submitAndExit(reason: 'malpractice');
          }
        });
      }
    }

    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // If exam prepared but student hasn't started, show Start screen
    if (!_examStarted) {
      return Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _studentName ?? 'Student',
                style: const TextStyle(fontSize: 16),
              ),
              Text(
                _regNo ?? '',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ],
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.exam.title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text('Duration: ${_durationMinutes} mins'),
                const SizedBox(height: 24),
                if (_cameraEnabled)
                  const Text(
                    'This exam requires front-camera monitoring. You will be asked to grant camera permission.',
                    textAlign: TextAlign.center,
                  ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    await _beginExam();
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    child: Text('Start Exam'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final q = questions[_questionOrder[currentIndex]];
    answers.putIfAbsent(q.id!, () => <int>{});

    return WillPopScope(
      onWillPop: () async => false,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _studentName ?? 'Student',
                style: const TextStyle(fontSize: 16),
              ),
              Text(
                _regNo ?? '',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Chip(
                label: Text(
                  _fmt(remainingSeconds),
                  style: const TextStyle(color: Colors.white),
                ),
                backgroundColor: Colors.black,
              ),
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              /// 🔽 SCROLLABLE QUESTION AREA
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListTile(
                          title: Text(
                            'Question ${currentIndex + 1} of ${questions.length}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(q.text ?? ''),
                        ),

                        if (q.imagePath != null)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Image.network(
                              q.imagePath!,
                              fit: BoxFit.contain,
                            ),
                          ),

                        ...List.generate(q.options.length, (i) {
                          return CheckboxListTile(
                            value: answers[q.id]!.contains(i),
                            title: Text(q.options[i]),
                            onChanged: (v) {
                              setState(() {
                                if (q.type == QuestionType.single) {
                                  answers[q.id]!.clear();
                                }
                                v == true
                                    ? answers[q.id]!.add(i)
                                    : answers[q.id]!.remove(i);
                              });
                            },
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              /// 🔽 FIXED BUTTON (never scrolls)
              ElevatedButton(
                onPressed: !_answeredCurrent
                    ? null
                    : () async {
                        if (currentIndex == questions.length - 1) {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (_) => AlertDialog(
                              title: const Text('Submit Exam'),
                              content: const Text(
                                'Are you sure you want to submit?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text('Submit'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            _submitAndExit(reason: 'normal');
                          }
                        } else {
                          setState(() => currentIndex++);
                        }
                      },
                child: Text(
                  currentIndex == questions.length - 1 ? 'Submit' : 'Next',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _examTimer?.cancel();
    _controlTimer?.cancel();
    _blockTimer?.cancel();
    _networkTimer?.cancel();
    _screenshotSub?.cancel();

    _stopCameraMonitoring();

    if (Platform.isAndroid) {
      _androidSecurityChannel.setMethodCallHandler(null);
    }

    super.dispose();
  }
}

// ================= RESULT =================

class _ExamResultScreen extends StatelessWidget {
  final String reason;
  const _ExamResultScreen({required this.reason});

  @override
  Widget build(BuildContext context) {
    String msg;
    switch (reason) {
      case 'malpractice':
        msg = 'Exam auto-submitted due to malpractice.';
        break;
      case 'blocked':
        msg = 'You were blocked by the faculty.';
        break;
      case 'teacher_stop':
        msg = 'Exam stopped by faculty.';
        break;
      case 'network_lost':
        msg = 'Exam auto-submitted due to network issue.';
        break;
      case 'time_over':
        msg = 'Time over. Exam auto submitted.';
        break;
      case 'camera_failed':
        msg =
            'Camera failed for over 90 seconds. Exam auto-submitted. Please contact faculty.';
        break;
      default:
        msg = 'Exam submitted successfully.';
    }

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.info, size: 80),
            const SizedBox(height: 16),
            Text(msg, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const StudentDashboardScreen(),
                  ),
                  (_) => false,
                );
              },
              child: const Text('Back to Dashboard'),
            ),
          ],
        ),
      ),
    );
  }
}
