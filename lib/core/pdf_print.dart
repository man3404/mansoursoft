import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'format.dart';

// ═══════════════════════════════════════════════
//  الطباعة و PDF (فاتورة بيع A4 + تقارير جداول)
//  الخط العربي (Tajawal) مضمَّن في التطبيق، فالطباعة تعمل دون إنترنت.
// ═══════════════════════════════════════════════

const _gold700 = PdfColor.fromInt(0xFF7B561F);
const _gold800 = PdfColor.fromInt(0xFF5C411C);
const _gold100 = PdfColor.fromInt(0xFFF4EAD0);
const _gold50 = PdfColor.fromInt(0xFFFBF7EC);
const _gold300 = PdfColor.fromInt(0xFFDCBD6F);
const _muted = PdfColor.fromInt(0xFF78716C);

pw.ThemeData? _themeCache;

Future<pw.ThemeData> _theme() async {
  if (_themeCache != null) return _themeCache!;
  final base =
      pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal-Regular.ttf'));
  final bold =
      pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal-Bold.ttf'));
  _themeCache = pw.ThemeData.withFont(base: base, bold: bold);
  return _themeCache!;
}

pw.MemoryImage? _logoCache;

Future<pw.MemoryImage> _logo() async {
  return _logoCache ??= pw.MemoryImage(
      (await rootBundle.load('assets/images/logo.png')).buffer.asUint8List());
}

String _now() {
  final d = DateTime.now();
  return '${dateStr(d)} ${two(d.hour)}:${two(d.minute)}';
}

pw.Widget _box(String title, List<List<String>> rows) {
  return pw.Container(
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _gold300),
      borderRadius: pw.BorderRadius.circular(6),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          color: _gold100,
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: pw.Text(title,
              style:
                  pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.all(8),
          child: pw.Column(
            children: [
              for (final r in rows)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2),
                  child: pw.Row(
                    children: [
                      pw.SizedBox(
                        width: 70,
                        child: pw.Text(r[0],
                            style: const pw.TextStyle(
                                color: _muted, fontSize: 10)),
                      ),
                      pw.Expanded(
                        child: pw.Text(r[1],
                            style: pw.TextStyle(
                                fontSize: 10, fontWeight: pw.FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// فاتورة بيع بتنسيق A4 — sale كما تعيده عملية «sale»
Future<void> printInvoice(Map<String, dynamic> sale,
    {Map<String, dynamic>? warehouse}) async {
  final theme = await _theme();
  final logo = await _logo();
  final items = (sale['items'] as List? ?? const [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
  final total = n(sale['total']);
  final discount = n(sale['discount']);
  final net = total - discount;
  final credit = isCredit(sale['payment_method']);
  final remaining = n(sale['remaining']);
  final status =
      credit ? (remaining > 0 ? 'آجل — غير مسدد' : 'آجل — مسدد') : 'مدفوعة';
  final whName =
      txt(warehouse?['name']).isEmpty ? 'المستودع' : txt(warehouse?['name']);
  final totalQty = items.fold<double>(0, (a, i) => a + n(i['quantity']));

  final no = invoiceNum(sale['invoice_no']);
  final doc = pw.Document(title: 'فاتورة $no', author: 'MansourSoft');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      textDirection: pw.TextDirection.rtl,
      theme: theme,
      footer: (c) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('شكراً لتعاملكم معنا · MansourSoft',
              style: const pw.TextStyle(fontSize: 8, color: _muted)),
          pw.Text('طُبعت: ${_now()}',
              style: const pw.TextStyle(fontSize: 8, color: _muted)),
        ],
      ),
      build: (c) => [
        // الرأس
        pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _gold300),
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Row(
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(0, 10, 12, 10),
                child: pw.Image(logo, width: 44, height: 44),
              ),
              pw.Expanded(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.all(12),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        whName,
                        style: pw.TextStyle(
                            fontSize: 18,
                            fontWeight: pw.FontWeight.bold,
                            color: _gold800),
                      ),
                      if (txt(warehouse?['location']).isNotEmpty)
                        pw.Text(txt(warehouse?['location']),
                            style:
                                const pw.TextStyle(fontSize: 9, color: _muted)),
                    ],
                  ),
                ),
              ),
              pw.Container(
                color: _gold700,
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: pw.Column(
                  children: [
                    pw.Text(
                      'فاتورة بيع',
                      style: pw.TextStyle(
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white),
                    ),
                    pw.Text('SALES INVOICE',
                        style: const pw.TextStyle(
                            fontSize: 7, color: PdfColors.white)),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      no,
                      textDirection: pw.TextDirection.ltr,
                      style: pw.TextStyle(
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 12),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: _box('بيانات الفاتورة', [
                ['رقم الفاتورة', no],
                ['التاريخ', txt(sale['date'])],
                [
                  'طريقة الدفع',
                  txt(sale['payment_method']).isEmpty
                      ? payCash
                      : txt(sale['payment_method'])
                ],
                ['الحالة', status],
              ]),
            ),
            pw.SizedBox(width: 10),
            pw.Expanded(
              child: _box('بيانات العميل', [
                [
                  'الاسم',
                  txt(sale['customer']).isEmpty
                      ? 'عميل نقدي'
                      : txt(sale['customer'])
                ],
                [
                  'الجوال',
                  txt(sale['phone']).isEmpty ? '—' : txt(sale['phone'])
                ],
              ]),
            ),
          ],
        ),
        pw.SizedBox(height: 12),
        // ملخص الفاتورة أعلى الصفحة
        _statsGrid([
          ['الإجمالي', money(total)],
          if (discount > 0) ['الخصم', money(discount)],
          ['الصافي', money(net)],
          if (credit) ['المسدد', money(net - remaining)],
          if (credit) ['المتبقي', money(remaining)],
          ['عدد الأصناف', '${items.length}'],
          ['إجمالي الكميات', qty(totalQty)],
        ], false),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          // من اليمين إلى اليسار: # ← الصنف ← الوحدة ← الكمية ← السعر ← الإجمالي
          headers: ['الإجمالي', 'السعر', 'الكمية', 'الوحدة', 'الصنف', '#'],
          data: [
            for (var i = 0; i < items.length; i++)
              [
                money(items[i]['total']),
                money(items[i]['price']),
                qty(items[i]['quantity']),
                txt(items[i]['unit']).isEmpty ? '—' : txt(items[i]['unit']),
                txt(items[i]['code']).isEmpty
                    ? txt(items[i]['name'])
                    : '${items[i]['name']}  (${items[i]['code']})',
                '${i + 1}',
              ],
          ],
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
              fontSize: 10),
          headerDecoration: const pw.BoxDecoration(color: _gold800),
          cellStyle: const pw.TextStyle(fontSize: 10),
          cellAlignment: pw.Alignment.center,
          cellAlignments: {4: pw.Alignment.centerRight},
          columnWidths: {
            0: const pw.FlexColumnWidth(1.8),
            1: const pw.FlexColumnWidth(1.5),
            2: const pw.FlexColumnWidth(1.2),
            3: const pw.FlexColumnWidth(1.2),
            4: const pw.FlexColumnWidth(4),
            5: const pw.FixedColumnWidth(24),
          },
          oddRowDecoration: const pw.BoxDecoration(color: _gold50),
          border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: _gold100)),
        ),
        if (txt(sale['notes']).isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 12),
            child: pw.Text('ملاحظات: ${sale['notes']}',
                style: const pw.TextStyle(fontSize: 9.5)),
          ),
        pw.SizedBox(height: 40),
        pw.Row(
          children: [
            for (final t in ['توقيع المستلم', 'توقيع البائع'])
              pw.Expanded(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 30),
                  child: pw.Column(
                    children: [
                      pw.Container(
                        height: 28,
                        decoration: const pw.BoxDecoration(
                          border:
                              pw.Border(bottom: pw.BorderSide(color: _muted)),
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(t,
                          style:
                              const pw.TextStyle(fontSize: 9, color: _muted)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
  await Printing.layoutPdf(
      name: 'فاتورة-$no.pdf', onLayout: (_) async => doc.save());
}

/// بطاقات الإحصاء أعلى الصفحة: العنوان صغير والقيمة بارزة
pw.Widget _statsGrid(List<List<String>> stats, bool landscape) {
  final cols = landscape ? 6 : 4;
  final avail =
      (landscape ? PdfPageFormat.a4.height : PdfPageFormat.a4.width) - 48;
  final w = (avail - 8 * (cols - 1)) / cols;
  return pw.Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final s in stats)
        pw.Container(
          width: w,
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: pw.BoxDecoration(
            color: _gold50,
            border: pw.Border.all(color: _gold300),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(s[0],
                  style: const pw.TextStyle(fontSize: 8, color: _muted)),
              pw.SizedBox(height: 2),
              pw.Text(
                s.length > 1 ? s[1] : '',
                style: pw.TextStyle(
                    fontSize: 11.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _gold800),
              ),
            ],
          ),
        ),
    ],
  );
}

/// تقرير جدول عام: عنوان + إحصاءات أعلى الصفحة + جدول
Future<void> printTable({
  required String title,
  String subtitle = '',
  required List<String> headers,
  required List<List<String>> rows,
  List<List<String>> totals = const [],
}) async {
  final theme = await _theme();
  final logo = await _logo();
  // رقم الفاتورة لا يُطبع، والأعمدة تُرتَّب من اليمين إلى اليسار
  const hidden = {'الفاتورة', 'رقم الفاتورة'};
  final keep = [
    for (var i = 0; i < headers.length; i++)
      if (!hidden.contains(headers[i])) i,
  ].reversed.toList();
  final rtlHeaders = [for (final i in keep) headers[i]];
  final rtlRows = [
    for (final r in rows) [for (final i in keep) i < r.length ? r[i] : ''],
  ];
  final landscape = rtlHeaders.length > 6;
  final doc = pw.Document(title: title, author: 'MansourSoft');
  doc.addPage(
    pw.MultiPage(
      pageFormat: landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      textDirection: pw.TextDirection.rtl,
      theme: theme,
      header: (c) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 8),
        margin: const pw.EdgeInsets.only(bottom: 8),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: _gold300, width: 2)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  title,
                  style: pw.TextStyle(
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                      color: _gold800),
                ),
                if (subtitle.isNotEmpty)
                  pw.Text(subtitle,
                      style: const pw.TextStyle(fontSize: 9, color: _muted)),
              ],
            ),
            pw.Row(
              children: [
                pw.Text(
                  'MansourSoft',
                  style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                      color: _gold700),
                ),
                pw.SizedBox(width: 6),
                pw.Image(logo, width: 24, height: 24),
              ],
            ),
          ],
        ),
      ),
      footer: (c) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('طُبع: ${_now()}',
              style: const pw.TextStyle(fontSize: 8, color: _muted)),
          pw.Text('صفحة ${c.pageNumber} من ${c.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: _muted)),
        ],
      ),
      build: (c) => [
        // الإحصاءات أعلى الصفحة
        if (totals.isNotEmpty) ...[
          _statsGrid(totals, landscape),
          pw.SizedBox(height: 14)
        ],
        pw.TableHelper.fromTextArray(
          headers: rtlHeaders,
          data: rtlRows,
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
              fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: _gold800),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          cellAlignment: pw.Alignment.center,
          oddRowDecoration: const pw.BoxDecoration(color: _gold50),
          border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: _gold100)),
        ),
      ],
    ),
  );
  await Printing.layoutPdf(
      name: '$title.pdf', onLayout: (_) async => doc.save());
}
