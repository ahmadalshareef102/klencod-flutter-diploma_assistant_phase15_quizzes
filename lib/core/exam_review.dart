import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'exam_logic.dart';
import 'exam_models.dart';
import 'models.dart';

/// مراجعة أسئلة الطالب المحفوظة: نص وPDF للطالب.
///
/// البيانات محفوظة أصلاً دون تغيير مخطط: أسئلة الاختبار لقطة في
/// exams.items، وإجابة الطالب ودرجة كل سؤال في exam_results
/// (answers/earned)، فهذه الدوال تعرضها وتشاركها فقط.

String _statusLabel(QStatus s) {
  switch (s) {
    case QStatus.correct:
      return 'صحيحة';
    case QStatus.partial:
      return 'جزئية';
    case QStatus.wrong:
      return 'خاطئة';
    case QStatus.blank:
      return 'بلا إجابة';
    case QStatus.pending:
      return 'بانتظار التصحيح';
  }
}

/// نص مراجعة جاهز للإرسال للطالب (واتساب أو غيره).
String buildReviewText({
  required Exam exam,
  required String studentName,
  required ExamResult result,
}) {
  final pct = exam.total == 0 ? 0 : result.score / exam.total * 100;
  final b = StringBuffer()
    ..writeln('مراجعة اختبار: ${exam.title}')
    ..writeln('الطالب: $studentName')
    ..writeln(
        'الدرجة: ${fmtNum(result.score)} / ${fmtNum(exam.total)} (${pct.toStringAsFixed(1)}%)')
    ..writeln();
  if (result.manual || result.answers.isEmpty) {
    b.writeln('هذه درجة أُدخلت يدوياً، فلا توجد إجابات محفوظة للمراجعة.');
    return b.toString().trim();
  }
  for (var i = 0; i < exam.items.length; i++) {
    final q = exam.items[i];
    final k = '${q.id ?? 0}';
    final ans = result.answers[k];
    final earned = result.earned[k];
    final st = statusOf(q, ans, earned);
    b
      ..writeln(
          'سؤال ${i + 1} (${_statusLabel(st)} — ${earned == null ? '—' : fmtNum(earned)}/${fmtNum(q.points)}): ${q.text}')
      ..writeln('إجابتك: ${studentAnswerText(q, ans)}');
    if (q.type != QType.essay &&
        (st == QStatus.wrong || st == QStatus.blank)) {
      b.writeln('الإجابة الصحيحة: ${q.answerDisplay}');
    }
    b.writeln();
  }
  return b.toString().trim();
}

/// PDF مراجعة للطالب بنفس المحتوى.
Future<Uint8List> buildReviewPdf({
  required String institute,
  required Exam exam,
  required String studentName,
  required ExamResult result,
}) async {
  final theme = pw.ThemeData.withFont(
    base: pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Regular.ttf')),
    bold: pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Bold.ttf')),
  );
  const navy = PdfColor.fromInt(0xFF2F5496);
  pw.Widget t(String s,
          {double size = 11, bool bold = false, PdfColor? color}) =>
      pw.Text(s,
          textAlign: pw.TextAlign.right,
          textDirection: pw.TextDirection.rtl,
          style: pw.TextStyle(
              fontSize: size, fontWeight: bold ? pw.FontWeight.bold : null, color: color));
  final pct = exam.total == 0 ? 0 : result.score / exam.total * 100;
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageTheme: pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 32),
      theme: theme,
      textDirection: pw.TextDirection.rtl,
    ),
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    build: (ctx) => <pw.Widget>[
      pw.Center(child: t(institute, size: 12, bold: true, color: navy)),
      pw.SizedBox(height: 4),
      pw.Center(child: t('مراجعة اختبار: ${exam.title}', size: 17, bold: true, color: navy)),
      pw.SizedBox(height: 4),
      pw.Center(
          child: t(
              'الطالب: $studentName   |   الدرجة: ${fmtNum(result.score)} / ${fmtNum(exam.total)} (${pct.toStringAsFixed(1)}%)',
              size: 11,
              bold: true)),
      pw.SizedBox(height: 12),
      if (result.manual || result.answers.isEmpty)
        t('هذه درجة أُدخلت يدوياً، فلا توجد إجابات محفوظة للمراجعة.')
      else
        for (var i = 0; i < exam.items.length; i++)
          _questionCard(i, exam, result, t, navy),
    ],
  ));
  return doc.save();
}

pw.Widget _questionCard(
  int i,
  Exam exam,
  ExamResult result,
  pw.Widget Function(String, {double size, bool bold, PdfColor? color}) t,
  PdfColor navy,
) {
  final q = exam.items[i];
  final k = '${q.id ?? 0}';
  final ans = result.answers[k];
  final earned = result.earned[k];
  final st = statusOf(q, ans, earned);
  return pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 10),
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: PdfColors.grey400),
      borderRadius: pw.BorderRadius.circular(8),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: <pw.Widget>[
        t('سؤال ${i + 1} — ${_statusLabel(st)} (${earned == null ? '—' : fmtNum(earned)}/${fmtNum(q.points)})',
            bold: true, color: navy),
        pw.SizedBox(height: 4),
        t(q.text),
        pw.SizedBox(height: 4),
        t('إجابتك: ${studentAnswerText(q, ans)}', bold: true),
        if (q.type != QType.essay &&
            (st == QStatus.wrong || st == QStatus.blank))
          t('الإجابة الصحيحة: ${q.answerDisplay}',
              bold: true, color: PdfColors.green800),
      ],
    ),
  );
}
