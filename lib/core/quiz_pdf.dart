import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'exam_models.dart';
import 'lecture_plan.dart';
import 'models.dart';

/// المرحلة 15: طباعة أوراق الكوز القصير — كل ورقة A4 فيها 4 كوزات
/// بخطوط قص، وكل كوز لطالب محدد باسمه ورقمه وباركود يربطه بالكوز،
/// وفقاعات تظليل للإجابات وعلامات زوايا سوداء لقراءة الصورة.
/// مواضع الفقاعات والعلامات من هندسة lecture_plan المشتركة مع
/// قارئ التظليل، فلا تنفصل الطباعة عن القراءة.

const _navy = PdfColor.fromInt(0xFF2F5496);
const _letters = <String>['أ', 'ب', 'ج', 'د'];

Future<pw.ThemeData> _theme() async => pw.ThemeData.withFont(
      base: pw.Font.ttf(
          await rootBundle.load('assets/fonts/Cairo-Regular.ttf')),
      bold:
          pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Bold.ttf')),
    );

pw.Widget _txt(String s,
        {double size = 10,
        bool bold = false,
        PdfColor color = PdfColors.black,
        pw.TextAlign align = pw.TextAlign.right,
        int maxLines = 1}) =>
    pw.Text(
      s,
      textAlign: align,
      textDirection: pw.TextDirection.rtl,
      maxLines: maxLines,
      overflow: pw.TextOverflow.clip,
      style: pw.TextStyle(
        fontSize: size,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: color,
      ),
    );

/// ورقة كوز طالب واحد بحجم ربع A4 تماماً، بمواضع مطلقة.
pw.Widget _slip({
  required String institute,
  required String courseName,
  required Exam exam,
  required Student student,
}) {
  final paper = buildPaper(exam, student.id ?? 0);
  final n = paper.length;
  final rowH = (quizQuestionsBottom - quizQuestionsTop) / n;
  final segW = (quizOptionsRight - quizOptionsLeft) / 4;
  final children = <pw.Widget>[];

  // علامات الزوايا الأربع (مربعات سوداء مصمتة)
  for (final (nx, ny) in quizMarkCenters()) {
    children.add(pw.Positioned(
      left: nx * quizSlipW - quizMarkSize / 2,
      top: ny * quizSlipH - quizMarkSize / 2,
      child: pw.Container(
          width: quizMarkSize, height: quizMarkSize, color: PdfColors.black),
    ));
  }

  // الترويسة: QR يساراً، والبيانات يميناً
  children.add(pw.Positioned(
    left: 26,
    top: 22,
    child: pw.BarcodeWidget(
      barcode: pw.Barcode.qrCode(),
      data: quizPayload(exam.id ?? 0, student.id ?? 0),
      width: 54,
      height: 54,
      drawText: false,
    ),
  ));
  children.add(pw.Positioned(
    left: 86,
    top: 20,
    child: pw.SizedBox(
      width: quizSlipW - 86 - 24,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          _txt(institute, size: 8.5, color: _navy),
          _txt('كوز قصير — $courseName', size: 12.5, bold: true, color: _navy),
          _txt(exam.title, size: 9, color: PdfColors.grey800),
          _txt('الطالب: ${student.name}   رقم: ${student.number}',
              size: 10, bold: true),
        ],
      ),
    ),
  ));
  children.add(pw.Positioned(
    left: 24,
    top: 73,
    child: pw.SizedBox(
      width: quizSlipW - 48,
      child: _txt('ظلّل دائرة واحدة لكل سؤال بقلم غامق، ولا تظلّل المربعات السوداء في الزوايا',
          size: 7.5, color: PdfColors.grey700, align: pw.TextAlign.center),
    ),
  ));

  // الأسئلة وفقاعاتها
  for (var row = 0; row < n; row++) {
    final pq = paper[row];
    final rowTop = quizQuestionsTop + row * rowH;
    children.add(pw.Positioned(
      left: 22,
      top: rowTop + 1,
      child: pw.SizedBox(
        width: quizSlipW - 44,
        child: _txt('${row + 1}. ${pq.question.text}',
            size: n > 8 ? 8.5 : 9.5, bold: true, maxLines: 2),
      ),
    ));
    final opts = pq.displayOptions;
    for (var opt = 0; opt < opts.length; opt++) {
      final (nx, ny) = quizBubbleCenter(n, row, opt);
      final cx = nx * quizSlipW;
      final cy = ny * quizSlipH;
      children.add(pw.Positioned(
        left: cx - quizBubbleRadius,
        top: cy - quizBubbleRadius,
        child: pw.Container(
          width: quizBubbleRadius * 2,
          height: quizBubbleRadius * 2,
          decoration: pw.BoxDecoration(
            shape: pw.BoxShape.circle,
            border: pw.Border.all(color: PdfColors.black, width: 1.1),
          ),
        ),
      ));
      final label = '${_letters[opt]}) ${opts[opt]}';
      children.add(pw.Positioned(
        left: cx - segW + 13,
        top: cy - 6,
        child: pw.SizedBox(
          width: segW - 24,
          child: _txt(label, size: label.length > 16 ? 7 : 8),
        ),
      ));
    }
    if (row < n - 1) {
      children.add(pw.Positioned(
        left: 22,
        top: rowTop + rowH - 1,
        child: pw.Container(
            width: quizSlipW - 44, height: 0.4, color: PdfColors.grey300),
      ));
    }
  }

  return pw.SizedBox(
    width: quizSlipW,
    height: quizSlipH,
    child: pw.Stack(children: children),
  );
}

/// خطوط قص متقطعة في منتصف الصفحة (بين الكوزات الأربعة).
List<pw.Widget> _cutLines() {
  final out = <pw.Widget>[];
  const pageW = 595.28;
  const pageH = 841.89;
  for (var y = 6.0; y < pageH - 6; y += 12) {
    out.add(pw.Positioned(
      left: pageW / 2 - 0.4,
      top: y,
      child: pw.Container(width: 0.8, height: 6, color: PdfColors.grey500),
    ));
  }
  for (var x = 6.0; x < pageW - 6; x += 12) {
    out.add(pw.Positioned(
      left: x,
      top: pageH / 2 - 0.4,
      child: pw.Container(width: 6, height: 0.8, color: PdfColors.grey500),
    ));
  }
  return out;
}

pw.Page _page(pw.ThemeData theme, List<pw.Widget> slips) {
  // المواضع فيزيائية: ربعان في كل صف، بلا هوامش حتى يكون
  // كل كوز ربع A4 تماماً بعد القص.
  final positions = <(double, double)>[
    (0, 0),
    (quizSlipW, 0),
    (0, quizSlipH),
    (quizSlipW, quizSlipH),
  ];
  return pw.Page(
    pageTheme: pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      theme: theme,
    ),
    build: (_) => pw.Stack(children: <pw.Widget>[
      ..._cutLines(),
      for (var i = 0; i < slips.length && i < 4; i++)
        pw.Positioned(
            left: positions[i].$1, top: positions[i].$2, child: slips[i]),
    ]),
  );
}

/// أوراق كوز كل الطلاب: 4 في كل صفحة A4.
Future<Uint8List> buildQuizSheetsPdf({
  required String institute,
  required String courseName,
  required Exam exam,
  required List<Student> students,
}) async {
  final theme = await _theme();
  final doc = pw.Document(title: exam.title, author: institute);
  for (var i = 0; i < students.length; i += 4) {
    final chunk = students.skip(i).take(4).toList();
    doc.addPage(_page(theme, <pw.Widget>[
      for (final s in chunk)
        _slip(
            institute: institute,
            courseName: courseName,
            exam: exam,
            student: s),
    ]));
  }
  return doc.save();
}

/// إعادة طباعة ورقة طالب واحد (غائب مثلاً) بنفس ترتيبه الحتمي.
Future<Uint8List> buildQuizSheetSinglePdf({
  required String institute,
  required String courseName,
  required Exam exam,
  required Student student,
}) async {
  final theme = await _theme();
  final doc = pw.Document(title: exam.title, author: institute);
  doc.addPage(_page(theme, <pw.Widget>[
    _slip(
        institute: institute,
        courseName: courseName,
        exam: exam,
        student: student),
  ]));
  return doc.save();
}
