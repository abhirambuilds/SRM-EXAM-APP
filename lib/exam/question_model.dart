enum QuestionType { single, multi }

class Question {
  final String? id; // DB id
  final String? examId; // FK to exams
  final String? text; // text question
  final String? imagePath;
  final QuestionType type;
  final List<String> options;
  final List<int> correctAnswers;
  final int marks;
  final List<int> optionOrder;

  const Question({
    this.id,
    this.examId,
    this.text,
    this.imagePath,
    required this.type,
    required this.options,
    required this.correctAnswers,
    required this.marks,
    required this.optionOrder
  });

  // ---------- HELPERS ----------

  bool get isImageQuestion => imagePath != null && imagePath!.isNotEmpty;

  bool get isTextQuestion => text != null && text!.isNotEmpty;
}
