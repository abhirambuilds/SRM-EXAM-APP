import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

class ExcelTemplatePreviewScreen extends StatelessWidget {
  const ExcelTemplatePreviewScreen({super.key});

  Future<void> _downloadTemplate(BuildContext context) async {
    try {
      final csv = StringBuffer();
      csv.writeln('question_text,options,type,correct_answers,marks');
      csv.writeln('What is 2+2?,1|2|3|4,single,D,1');
      csv.writeln(
          'Capital of India?,Delhi|Mumbai|Chennai|Kolkata,single,A,1');
      csv.writeln('Select prime numbers,2|3|4|5,multi,A,C,2');
      csv.writeln('Choose vowels,A|B|C|E,multi,A , D,2');

      final now = DateTime.now();
      final fileName =
          'exam_question_template_${DateFormat('yyyyMMdd_HHmm').format(now)}.csv';

      File file;
      if (Platform.isAndroid) {
        final dir = Directory('/storage/emulated/0/Download');
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        file = File(p.join(dir.path, fileName));
      } else {
        final dir = Directory.systemTemp;
        file = File(p.join(dir.path, fileName));
      }

      await file.writeAsString(csv.toString(), flush: true);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Template downloaded: ${file.path}')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Download failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Excel Upload Template'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowColor: MaterialStateProperty.all(
                    Colors.grey.shade300,
                  ),
                  border: TableBorder.all(color: Colors.grey),
                  columns: const [
                    DataColumn(label: Text('question_text')),
                    DataColumn(label: Text('options')),
                    DataColumn(label: Text('type')),
                    DataColumn(label: Text('correct_answers')),
                    DataColumn(label: Text('marks')),
                  ],
                  rows: const [
                    DataRow(cells: [
                      DataCell(Text('What is 2+2?')),
                      DataCell(Text('1|2|3|4')),
                      DataCell(Text('single')),
                      DataCell(Text('D')),
                      DataCell(Text('1')),
                    ]),
                    DataRow(cells: [
                      DataCell(Text('Capital of India?')),
                      DataCell(
                          Text('Delhi|Mumbai|Chennai|Kolkata')),
                      DataCell(Text('single')),
                      DataCell(Text('A')),
                      DataCell(Text('1')),
                    ]),
                    DataRow(cells: [
                      DataCell(Text('Select prime numbers')),
                      DataCell(Text('2|3|4|5')),
                      DataCell(Text('multi')),
                      DataCell(Text('A,C')),
                      DataCell(Text('2')),
                    ]),
                    DataRow(cells: [
                      DataCell(Text('Choose vowels')),
                      DataCell(Text('A|B|C|E')),
                      DataCell(Text('multi')),
                      DataCell(Text('A , D')),
                      DataCell(Text('2')),
                    ]),
                  ],
                ),
              ),
            ),

          ],
        ),
      ),
    );
  }
}
