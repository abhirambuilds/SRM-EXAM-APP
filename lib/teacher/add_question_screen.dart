import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../exam/question_model.dart';

enum QuestionInputMode { text, image }

class AddQuestionScreen extends StatefulWidget {
  final Question? existingQuestion;

  const AddQuestionScreen({super.key, this.existingQuestion});

  @override
  State<AddQuestionScreen> createState() => _AddQuestionScreenState();
}

class _AddQuestionScreenState extends State<AddQuestionScreen> {
  final TextEditingController questionController = TextEditingController();
  final TextEditingController marksController = TextEditingController();
  final List<TextEditingController> optionControllers =
      List.generate(4, (_) => TextEditingController());

  QuestionType questionType = QuestionType.single;
  QuestionInputMode inputMode = QuestionInputMode.text;

  final Set<int> selectedCorrectAnswers = {};
  File? selectedImage;
  String? existingImageUrl;

  bool _saving = false;

  // ================= INIT =================

  @override
  void initState() {
    super.initState();
    final q = widget.existingQuestion;

    if (q != null) {
      questionType = q.type;
      marksController.text = q.marks.toString();
      selectedCorrectAnswers.addAll(q.correctAnswers);

      for (int i = 0; i < q.options.length && i < 4; i++) {
        optionControllers[i].text = q.options[i];
      }

      if (q.isTextQuestion) {
        inputMode = QuestionInputMode.text;
        questionController.text = q.text!;
        existingImageUrl = null;
      } else {
        inputMode = QuestionInputMode.image;
        existingImageUrl = q.imagePath;
        questionController.clear();
      }
    }
  }

  // ================= MODE SWITCH =================

  void _switchMode(QuestionInputMode mode) {
    setState(() {
      inputMode = mode;

      if (mode == QuestionInputMode.text) {
        // 🔥 CLEAR IMAGE COMPLETELY
        selectedImage = null;
        existingImageUrl = null;
      } else {
        // 🔥 CLEAR TEXT COMPLETELY
        questionController.clear();
      }
    });
  }

  // ================= IMAGE PICK =================

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery);

    if (image != null) {
      setState(() {
        selectedImage = File(image.path);
        existingImageUrl = null; // override old image
      });
    }
  }

  // ================= IMAGE UPLOAD =================

  Future<String?> _uploadQuestionImage(File file) async {
    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser!.id;

      final path =
          '$userId/question_${DateTime.now().millisecondsSinceEpoch}.jpg';

      await client.storage.from('question-images').upload(
            path,
            file,
            fileOptions: const FileOptions(upsert: true),
          );

      return client.storage.from('question-images').getPublicUrl(path);
    } catch (_) {
      _error('Image upload failed');
      return null;
    }
  }

  // ================= SAVE =================

  Future<void> _saveQuestion() async {
    if (_saving) return;

    final marks = int.tryParse(marksController.text.trim());
    if (marks == null || marks <= 0) {
      _error('Enter valid marks');
      return;
    }

    if (optionControllers.any((c) => c.text.trim().isEmpty)) {
      _error('Fill all options');
      return;
    }

    if (inputMode == QuestionInputMode.text &&
        questionController.text.trim().isEmpty) {
      _error('Enter question text');
      return;
    }

    if (inputMode == QuestionInputMode.image &&
        selectedImage == null &&
        existingImageUrl == null) {
      _error('Select question image');
      return;
    }

    if (selectedCorrectAnswers.isEmpty) {
      _error('Select correct answer(s)');
      return;
    }

    setState(() => _saving = true);

    String? imageUrl;

    if (inputMode == QuestionInputMode.image) {
      if (selectedImage != null) {
        imageUrl = await _uploadQuestionImage(selectedImage!);
        if (imageUrl == null) {
          setState(() => _saving = false);
          return;
        }
      } else {
        imageUrl = existingImageUrl;
      }
    }
    final options =optionControllers.map((c) => c.text.trim()).toList();
    final question = Question(
      text: inputMode == QuestionInputMode.text
          ? questionController.text.trim()
          : null,
      imagePath: inputMode == QuestionInputMode.image ? imageUrl : null,
      options: optionControllers.map((c) => c.text.trim()).toList(),
      correctAnswers: selectedCorrectAnswers.toList(),
      marks: marks,
      type: questionType,
      optionOrder: List.generate(options.length, (i) => i),
    );

    if (!mounted) return;

    setState(() => _saving = false);
    Navigator.pop(context, question);
  }

  // ================= HELPERS =================

  void _error(String msg) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  // ================= UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existingQuestion == null
              ? 'Add Question'
              : 'Edit Question',
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            SegmentedButton<QuestionInputMode>(
              segments: const [
                ButtonSegment(
                    value: QuestionInputMode.text, label: Text('Text')),
                ButtonSegment(
                    value: QuestionInputMode.image, label: Text('Image')),
              ],
              selected: {inputMode},
              onSelectionChanged: (v) => _switchMode(v.first),
            ),

            const SizedBox(height: 16),

            if (inputMode == QuestionInputMode.text)
              TextField(
                controller: questionController,
                decoration:
                    const InputDecoration(labelText: 'Question Text'),
              ),

            if (inputMode == QuestionInputMode.image) ...[
              ElevatedButton.icon(
                onPressed: _pickImage,
                icon: const Icon(Icons.upload),
                label: const Text('Pick Image'),
              ),
              const SizedBox(height: 12),
              if (selectedImage != null)
                Image.file(selectedImage!, height: 180)
              else if (existingImageUrl != null)
                Image.network(existingImageUrl!, height: 180),
            ],

            const SizedBox(height: 16),

            ...List.generate(4, (i) {
              return TextField(
                controller: optionControllers[i],
                decoration: InputDecoration(labelText: 'Option ${i + 1}'),
              );
            }),

            const SizedBox(height: 12),

            DropdownButtonFormField<QuestionType>(
              value: questionType,
              items: const [
                DropdownMenuItem(
                  value: QuestionType.single,
                  child: Text('Single Correct'),
                ),
                DropdownMenuItem(
                  value: QuestionType.multi,
                  child: Text('Multiple Correct'),
                ),
              ],
              onChanged: (v) {
                setState(() {
                  questionType = v!;
                  selectedCorrectAnswers.clear();
                });
              },
              decoration:
                  const InputDecoration(labelText: 'Question Type'),
            ),

            ...List.generate(4, (i) {
              return CheckboxListTile(
                title: Text('Correct Option ${i + 1}'),
                value: selectedCorrectAnswers.contains(i),
                onChanged: (v) {
                  setState(() {
                    if (questionType == QuestionType.single) {
                      selectedCorrectAnswers.clear();
                    }
                    v == true
                        ? selectedCorrectAnswers.add(i)
                        : selectedCorrectAnswers.remove(i);
                  });
                },
              );
            }),

            TextField(
              controller: marksController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Marks'),
            ),

            const SizedBox(height: 24),

            ElevatedButton(
              onPressed: _saving ? null : _saveQuestion,
              child: Text(_saving ? 'Saving...' : 'Save Question'),
            ),
          ],
        ),
      ),
    );
  }
}
