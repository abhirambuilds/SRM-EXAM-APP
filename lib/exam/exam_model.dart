// lib/models/exam_model.dart
import 'question_model.dart';

enum ExamStatus { notStarted, running, ended }

class Exam {
  final String id;
  final String title;
  final int durationMinutes;

  /// Stored as LOCAL time inside the app
  final DateTime startTime;

  /// True ONLY if teacher force-ended the exam
  final bool isStopped;
  final bool enableCameraMonitoring;
  final List<Question> questions;

  Exam({
    required this.id,
    required this.title,
    required this.durationMinutes,
    required this.startTime,
    this.isStopped = false,
    this.enableCameraMonitoring = false,
    List<Question>? questions,
  }) : questions = questions ?? [];

  DateTime get endTime =>
      startTime.add(Duration(minutes: durationMinutes));

  ExamStatus get status {
    final now = DateTime.now().toUtc(); // UTC time

    // 1️⃣ Not started — ignore isStopped
    if (now.isBefore(startTime)) {
      return ExamStatus.notStarted;
    }

    // 2️⃣ Time over — always ended
    if (now.isAfter(endTime)) {
      return ExamStatus.ended;
    }

    // 3️⃣ Running but teacher force-stopped
    if (isStopped) {
      return ExamStatus.ended;
    }

    // 4️⃣ Actively running
    return ExamStatus.running;
  }

  factory Exam.fromMap(
    Map<String, dynamic> row, {
    List<Question>? questions,
  }) {
    return Exam(
      id: row['id'] as String,
      title: row['title'] as String,
      durationMinutes: (row['duration_minutes'] ?? 0).toInt(),

      
      startTime: DateTime.parse(row['start_time']).toUtc(),

      isStopped: row['is_stopped'] == true,

      enableCameraMonitoring: 
        row['enable_camera_monitoring'] == true,
      questions: questions ?? [],
    );
  }
}
