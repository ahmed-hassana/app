import 'dart:io';
import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:open_filex/open_filex.dart';
import '../core/fmt.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'widgets.dart';

/// شاشة تصدير المنتجات — Excel / PDF
/// اختيار الأعمدة + شريحة الربح + تنسيق احترافي
class ExportProductsScreen extends StatefulWidget {
  const ExportProductsScreen({super.key});
  @override
  State<ExportProductsScreen> createState() => _ExportProductsScreenState();
}

class _ExportProductsScreenState extends State<ExportProductsScreen> {
  // ✅ الأعمدة المتاحة
  bool _colName = true;
  bool _colSellPrice = true;
  bool _colPublicPrice = true;

  // ✅ الشريحة المختارة لحساب سعر البيع
  int? _selectedTierId;
  List<ProfitTier> _tiers = [];
  double _tierPercent = 0;

  // ✅ المنتجات
  List<Product> _products = [];
  bool _loading = true;

  // ✅ حالة التصدير
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final repo = context.read<Session>().repo!;
    try {
      // ✅ جلب الشرائح
      _tiers = await repo.tiers();
      if (_tiers.isNotEmpty) {
        _selectedTierId = _tiers.first.id;
        _tierPercent = _tiers.first.percent;
      }

      // ✅ جلب كل المنتجات (بدون ترقيم — كلهم)
      final q = ProductQuery()
        ..perPage = 10000
        ..page = 1;
      final result = await repo.products(q);
      _products = result.items;

      setState(() => _loading = false);
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) {
        toast(context, 'فشل تحميل البيانات: $e', color: T.coral);
      }
    }
  }

  /// حساب سعر البيع حسب الشريحة
  double _calcSellPrice(Product p) {
    if (p.purchasePrice <= 0) return 0;
    return p.purchasePrice * (1 + _tierPercent / 100);
  }

  /// عدد الأعمدة المختارة
  int get _selectedColsCount {
    int c = 0;
    if (_colName) c++;
    if (_colSellPrice) c++;
    if (_colPublicPrice) c++;
    return c;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('📥 تصدير المنتجات'),
        backgroundColor: T.ink.withOpacity(.82),
        actions: [
          IconButton(
            onPressed: _loading ? null : _preview,
            icon: const Icon(Icons.preview_rounded, size: 20),
            tooltip: 'معاينة',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ═══ 1. اختيار الأعمدة ═══
                Panel(
                  border: T.azure.withOpacity(.35),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('📋 اختيار الأعمدة',
                          style: T.ts(14, w: FontWeight.w900)),
                      const SizedBox(height: 12),
                      _checkTile(
                        'اسم المنتج',
                        _colName,
                        (v) => setState(() => _colName = v),
                        Icons.label_rounded,
                        T.azure,
                      ),
                      _checkTile(
                        'سعر البيع (حسب الشريحة)',
                        _colSellPrice,
                        (v) => setState(() => _colSellPrice = v),
                        Icons.sell_rounded,
                        T.mint,
                      ),
                      _checkTile(
                        'سعر الجمهور',
                        _colPublicPrice,
                        (v) => setState(() => _colPublicPrice = v),
                        Icons.storefront_rounded,
                        T.violet,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ═══ 2. اختيار شريحة الربح ═══
                if (_colSellPrice)
                  Panel(
                    border: T.mint.withOpacity(.35),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('🏷️ شريحة الربح (لسعر البيع)',
                            style: T.ts(14, w: FontWeight.w900)),
                        const SizedBox(height: 12),
                        ..._tiers.map((t) => RadioListTile<int>(
                              title: Text('${t.name} · ${t.percent.toStringAsFixed(0)}%',
                                  style: T.ts(13, w: FontWeight.w700)),
                              value: t.id,
                              groupValue: _selectedTierId,
                              activeColor: T.mint,
                              dense: true,
                              onChanged: (v) {
                                setState(() {
                                  _selectedTierId = v;
                                  _tierPercent = t.percent;
                                });
                              },
                            )),
                        if (_tiers.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              '⚠️ لا توجد شرائح ربح — سعر البيع = سعر الشراء',
                              style: T.ts(12, c: T.amber, w: FontWeight.w700),
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),

                // ═══ 3. ملخص ═══
                Panel(
                  border: T.cyan.withOpacity(.35),
                  child: Row(
                    children: [
                      Expanded(
                        child: _summaryCell('المنتجات', '${_products.length}', T.azure),
                      ),
                      Expanded(
                        child: _summaryCell('الأعمدة', '$_selectedColsCount', T.mint),
                      ),
                      Expanded(
                        child: _summaryCell(
                          'الشريحة',
                          _tiers.isEmpty
                              ? '—'
                              : _tiers
                                  .firstWhere((t) => t.id == _selectedTierId,
                                      orElse: () => _tiers.first)
                                  .name,
                          T.violet,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // ═══ 4. أزرار التصدير ═══
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _exporting || _selectedColsCount == 0
                            ? null
                            : _exportExcel,
                        icon: _exporting
                            ? const SizedBox(
                                width: 16, height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.table_view_rounded, size: 18),
                        label: const Text('Excel / CSV'),
                        style: FilledButton.styleFrom(
                          backgroundColor: T.mint,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _exporting || _selectedColsCount == 0
                            ? null
                            : _exportPDF,
                        icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                        label: const Text('PDF'),
                        style: FilledButton.styleFrom(
                          backgroundColor: T.coral,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // ✅ زر طباعة مباشرة
                OutlinedButton.icon(
                  onPressed: _exporting || _selectedColsCount == 0
                      ? null
                      : _printDirect,
                  icon: const Icon(Icons.print_rounded, size: 18),
                  label: const Text('🖨️ طباعة مباشرة'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _checkTile(String label, bool value, ValueChanged<bool> onChanged,
      IconData icon, Color color) {
    return CheckboxListTile(
      title: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Text(label, style: T.ts(13, w: FontWeight.w700)),
        ],
      ),
      value: value,
      onChanged: onChanged,
      activeColor: color,
      dense: true,
      controlAffinity: ListTileControlAffinity.leading,
    );
  }

  Widget _summaryCell(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: T.ts(10, c: T.faint, w: FontWeight.w700)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value,
              style: T.ts(14, w: FontWeight.w900, c: color)),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════
  // ✅ معاينة
  // ═══════════════════════════════════════════
  void _preview() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: T.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: .75,
        minChildSize: .4,
        maxChildSize: .95,
        expand: false,
        builder: (_, sc) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Text('👁️ معاينة (${_products.length} منتج)',
                      style: T.ts(15, w: FontWeight.w900)),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                controller: sc,
                child: DataTable(
                  headingRowColor: MaterialStatePropertyAll(T.ink2),
                  headingTextStyle: T.ts(11, w: FontWeight.w900, c: T.text),
                  dataTextStyle: T.ts(11, w: FontWeight.w600),
                  columnSpacing: 16,
                  columns: [
                    if (_colName) const DataColumn(label: Text('اسم المنتج')),
                    if (_colSellPrice) const DataColumn(label: Text('سعر البيع')),
                    if (_colPublicPrice) const DataColumn(label: Text('سعر الجمهور')),
                  ],
                  rows: _products.take(30).map((p) {
                    return DataRow(cells: [
                      if (_colName)
                        DataCell(Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.ts(11, w: FontWeight.w800),
                        )),
                      if (_colSellPrice)
                        DataCell(Text(
                          money(_calcSellPrice(p), symbol: false),
                          style: T.ts(11, w: FontWeight.w700, c: T.mint, tabular: true),
                        )),
                      if (_colPublicPrice)
                        DataCell(Text(
                          money(p.publicPrice, symbol: false),
                          style: T.ts(11, w: FontWeight.w700, c: T.cyan, tabular: true),
                        )),
                    ]);
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════
  // ✅ تصدير Excel / CSV
  // ═══════════════════════════════════════════
  Future<void> _exportExcel() async {
    setState(() => _exporting = true);
    try {
      final tierName = _tiers.isEmpty
          ? 'بدون شريحة'
          : _tiers.firstWhere((t) => t.id == _selectedTierId,
              orElse: () => _tiers.first).name;

      final headers = <String>[
        if (_colName) 'اسم المنتج',
        if (_colSellPrice) 'سعر البيع ($tierName ${_tierPercent.toStringAsFixed(0)}%)',
        if (_colPublicPrice) 'سعر الجمهور',
      ];

      final rows = _products.map((p) {
        return [
          if (_colName) p.name,
          if (_colSellPrice) _calcSellPrice(p).toStringAsFixed(2),
          if (_colPublicPrice) (p.publicPrice).toStringAsFixed(2),
        ];
      }).toList();

      // ✅ توليد CSV مع BOM للـ Excel العربي
      final csv = StringBuffer();
      csv.writeln('\uFEFF${headers.join(',')}'); // BOM + Header
      for (final r in rows) {
        csv.writeln(r.map((c) => '"${c.toString().replaceAll('"', '""')}"').join(','));
      }

      // ✅ حفظ الملف
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/products_export.csv');
      await file.writeAsString(csv.toString(), flush: true);

      // ✅ مشاركة الملف
      await Share.shareXFiles(
        [XFile(file.path)],
        subject: 'تصدير المنتجات - $tierName',
        text: 'عدد المنتجات: ${_products.length}',
      );

      if (mounted) {
        toast(context, '✅ تم تصدير ${_products.length} منتج بنجاح');
      }
    } catch (e) {
      if (mounted) {
        toast(context, '❌ فشل التصدير: $e', color: T.coral);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // ═══════════════════════════════════════════
  // ✅ توليد PDF
  // ═══════════════════════════════════════════
  Future<pw.Document> _buildPDF() async {
    final pdf = pw.Document();
    final tierName = _tiers.isEmpty
        ? 'بدون شريحة'
        : _tiers.firstWhere((t) => t.id == _selectedTierId,
            orElse: () => _tiers.first).name;

    // ✅ تحميل خط عربي (باستخدام خط النظام)
    // ملاحظة: لو الخط مش شغال، هنستخدم خط افتراضي
    pw.Font? arabicFont;
    try {
      // محاولة تحميل خط من أصول فلاتر
      final fontData = await rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf');
      arabicFont = pw.Font.ttf(fontData);
    } catch (_) {
      arabicFont = null;
    }

    final defaultStyle = pw.TextStyle(
      font: arabicFont,
      fontSize: 9,
      fontWeight: pw.FontWeight.bold, // ✅ خط غليظ
    );

    final headerStyle = pw.TextStyle(
      font: arabicFont,
      fontSize: 11,
      fontWeight: pw.FontWeight.bold,
      color: PdfColors.white,
    );

    // ✅ بناء الجدول
    final tableHeaders = <String>[
      if (_colName) 'اسم المنتج',
      if (_colSellPrice) 'سعر البيع',
      if (_colPublicPrice) 'سعر الجمهور',
    ];

    final tableData = _products.map((p) {
      return <String>[
        if (_colName) p.name, // ✅ الاسم كامل بدون كسر
        if (_colSellPrice) money(_calcSellPrice(p), symbol: false),
        if (_colPublicPrice) money(p.publicPrice, symbol: false),
      ];
    }).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        textDirection: pw.TextDirection.rtl, // ✅ RTL للعربي
        header: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 10),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.blue, width: 2),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('قائمة المنتجات',
                  style: pw.TextStyle(
                    font: arabicFont,
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue900,
                  )),
              pw.Text('Talvo',
                  style: pw.TextStyle(
                    fontSize: 12,
                    color: PdfColors.grey700,
                  )),
            ],
          ),
        ),
        footer: (ctx) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 10),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('عدد المنتجات: ${_products.length}',
                  style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
              pw.Text('الشريحة: $tierName (${_tierPercent.toStringAsFixed(0)}%)',
                  style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
              pw.Text('صفحة ${ctx.pageNumber} من ${ctx.pagesCount}',
                  style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
            ],
          ),
        ),
        build: (ctx) => [
          // ✅ معلومات التصدير
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 15),
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColors.blue50,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                pw.Text('📦 المنتجات: ${_products.length}', style: defaultStyle),
                pw.Text('🏷️ الشريحة: $tierName', style: defaultStyle),
                pw.Text('📅 التاريخ: ${DateTime.now().toString().substring(0, 10)}',
                    style: defaultStyle),
              ],
            ),
          ),

          // ✅ الجدول
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            columnWidths: {
              if (_colName) 0: const pw.FlexColumnWidth(3), // ✅ عمود الاسم أعرض
              if (_colSellPrice) (_colName ? 1 : 0): const pw.FlexColumnWidth(1),
              if (_colPublicPrice)
                  (_colName && _colSellPrice ? 2 : (_colName || _colSellPrice ? 1 : 0)):
                      const pw.FlexColumnWidth(1),
            },
            children: [
              // ✅ رأس الجدول
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.blue800),
                children: tableHeaders
                    .map((h) => pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                              vertical: 8, horizontal: 6),
                          alignment: pw.Alignment.center,
                          child: pw.Text(h, style: headerStyle),
                        ))
                    .toList(),
              ),
              // ✅ صفوف البيانات
              ...tableData.asMap().entries.map((entry) {
                final idx = entry.key;
                final row = entry.value;
                final bgColor = idx % 2 == 0 ? PdfColors.white : PdfColors.grey100;
                return pw.TableRow(
                  decoration: pw.BoxDecoration(color: bgColor),
                  children: row.asMap().entries.map((cellEntry) {
                    final cellIdx = cellEntry.key;
                    final cellValue = cellEntry.value;
                    final isName = _colName && cellIdx == 0;
                    final isPrice = !isName;

                    return pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 6, horizontal: 6),
                      alignment: isName
                          ? pw.Alignment.centerRight
                          : pw.Alignment.center,
                      child: pw.Text(
                        cellValue,
                        maxLines: 1, // ✅ سطر واحد بدون كسر
                        overflow: pw.TextOverflow.clip, // ✅ بدون نقاط (...)
                        style: pw.TextStyle(
                          font: arabicFont,
                          fontSize: isName ? 8.5 : 9, // ✅ خط صغير
                          fontWeight: pw.FontWeight.bold, // ✅ غليظ (B)
                          color: isPrice ? PdfColors.blue900 : PdfColors.black,
                        ),
                      ),
                    );
                  }).toList(),
                );
              }),
            ],
          ),
        ],
      ),
    );

    return pdf;
  }

  // ═══════════════════════════════════════════
  // ✅ تصدير PDF
  // ═══════════════════════════════════════════
  Future<void> _exportPDF() async {
    setState(() => _exporting = true);
    try {
      final pdf = await _buildPDF();
      final bytes = await pdf.save();

      // ✅ حفظ الملف
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/products_export.pdf');
      await file.writeAsBytes(bytes);

      // ✅ مشاركة الملف
      await Share.shareXFiles(
        [XFile(file.path)],
        subject: 'تصدير المنتجات PDF',
        text: 'عدد المنتجات: ${_products.length}',
      );

      if (mounted) {
        toast(context, '✅ تم تصدير PDF بنجاح');
      }
    } catch (e) {
      if (mounted) {
        toast(context, '❌ فشل تصدير PDF: $e', color: T.coral);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // ═══════════════════════════════════════════
  // ✅ طباعة مباشرة
  // ═══════════════════════════════════════════
  Future<void> _printDirect() async {
    setState(() => _exporting = true);
    try {
      final pdf = await _buildPDF();

      await Printing.layoutPdf(
        name: 'products_export.pdf',
        onLayout: (format) async => pdf.save(),
      );

      if (mounted) {
        toast(context, '✅ تم إرسال الطباعة');
      }
    } catch (e) {
      if (mounted) {
        toast(context, '❌ فشل الطباعة: $e', color: T.coral);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}