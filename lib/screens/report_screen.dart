import 'dart:io';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/robot_telemetry.dart';

class ReportScreen extends StatefulWidget {
  final int totalScanned;
  final Map<String, FaultRecord> faults;

  const ReportScreen({
    super.key,
    required this.totalScanned,
    required this.faults,
  });

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _dateCtrl = TextEditingController(
    text: '${DateTime.now().day.toString().padLeft(2, '0')}/${DateTime.now().month.toString().padLeft(2, '0')}/${DateTime.now().year}',
  );
  bool _generating = false;

  Future<void> _generateAndSharePdf() async {
    setState(() => _generating = true);
    try {
      final doc = pw.Document();
      final faultList = widget.faults.values.toList();

      // 1. Sayfa: Özet Rapor (A4 Yatay)
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4.landscape,
          build: (ctx) => [
            pw.Header(
              level: 0,
              child: pw.Text(
                'CIM ENERJI - VATOZ VISION GUN SONU RAPORU',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.Text('Tarih: ${_dateCtrl.text}'),
            pw.SizedBox(height: 6),
            pw.Text('Toplam Taranan Panel Sayisi: ${widget.totalScanned} Adet'),
            pw.Text('Toplam Tespit Edilen Hasar: ${faultList.length} Adet'),
            pw.SizedBox(height: 12),
            pw.Text(
              'Tespit Edilen Panellerin Konumlari:',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            if (faultList.isEmpty)
              pw.Text('Bugun hasarli panel tespit edilmedi.')
            else
              ...faultList.asMap().entries.map((entry) {
                final i = entry.key + 1;
                final f = entry.value;
                return pw.Text(
                  '$i) ${f.table}. Masanin ${f.row}. Sirasinin ${f.panel}. Paneli - ${f.maxTemp.toStringAsFixed(1)} C (${f.zone.toUpperCase()})',
                );
              }),
          ],
        ),
      );

      // 2. ve Diğer Sayfalar: Her arızalı panel için ayrı görsel/bilgi sayfası (akış mantığı)
      for (final f in faultList) {
        pw.MemoryImage? img;
        if (f.imagePath != null && File(f.imagePath!).existsSync()) {
          final bytes = await File(f.imagePath!).readAsBytes();
          img = pw.MemoryImage(bytes);
        }

        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4.landscape,
            build: (ctx) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '${f.table}. Masanin ${f.row}. Sirasinin ${f.panel}. Paneli',
                  style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 6),
                pw.Text('Olculen Max Isi: ${f.maxTemp.toStringAsFixed(1)} C | Bolge: ${f.zone.toUpperCase()}'),
                pw.SizedBox(height: 12),
                if (img != null)
                  pw.Expanded(child: pw.Center(child: pw.Image(img)))
                else
                  pw.Container(
                    height: 220,
                    width: double.infinity,
                    decoration: pw.BoxDecoration(border: pw.Border.all()),
                    child: pw.Center(
                      child: pw.Text('Termal gorsel kaydi bekleniyor'),
                    ),
                  ),
              ],
            ),
          ),
        );
      }

      await Printing.layoutPdf(
        onLayout: (format) async => doc.save(),
        name: 'cim_enerji_rapor_${_dateCtrl.text.replaceAll('/', '-')}.pdf',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF hatasi: $e')),
      );
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  void dispose() {
    _dateCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final faultList = widget.faults.values.toList();

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        TextField(
          controller: _dateCtrl,
          decoration: const InputDecoration(
            labelText: 'Rapor Tarihi (elle duzenlenebilir)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: const Color(0xFF1A222D),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Toplam Taranan Panel: ${widget.totalScanned} Adet',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('Toplam Hasar: ${faultList.length} Adet',
                    style: const TextStyle(fontSize: 14, color: Colors.redAccent)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFE6A23C),
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: _generating ? null : _generateAndSharePdf,
          icon: const Icon(Icons.picture_as_pdf),
          label: Text(_generating ? 'PDF HAZIRLANIYOR...' : 'GUN SONU PDF OLUSTUR (A4 Yatay)'),
        ),
        const SizedBox(height: 14),
        const Text('Tespit Edilen Konumlar:', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        if (faultList.isEmpty)
          const Text('Henuz hasarli panel kaydi yok.', style: TextStyle(color: Colors.white54))
        else
          ...faultList.map((f) => ListTile(
                leading: const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
                title: Text('${f.table}. Masanin ${f.row}. Sirasinin ${f.panel}. Paneli'),
                subtitle: Text('${f.maxTemp.toStringAsFixed(1)} °C • Bolge: ${f.zone}'),
              )),
      ],
    );
  }
}
