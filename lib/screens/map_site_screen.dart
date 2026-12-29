import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../models/robot_telemetry.dart';

class MapSiteScreen extends StatefulWidget {
  final int rowsPerTable;
  final List<int> rowPanelCounts;
  final Set<String> completedPanels;
  final Map<String, FaultRecord> faults;
  final int activeRow;
  final int activePanel;
  final String direction;
  final void Function(int rowsPerTable) onRowsPerTableChanged;
  final void Function(List<int> counts) onProjectLoaded;
  final void Function(int row, int panel, String dir) onStartPositionSet;
  final void Function(int row, int panel) onToggleFault;
  final Future<void> Function() onResetWithBackup;

  const MapSiteScreen({
    super.key,
    required this.rowsPerTable,
    required this.rowPanelCounts,
    required this.completedPanels,
    required this.faults,
    required this.activeRow,
    required this.activePanel,
    required this.direction,
    required this.onRowsPerTableChanged,
    required this.onProjectLoaded,
    required this.onStartPositionSet,
    required this.onToggleFault,
    required this.onResetWithBackup,
  });

  @override
  State<MapSiteScreen> createState() => _MapSiteScreenState();
}

class _MapSiteScreenState extends State<MapSiteScreen> {
  Future<void> _pickProjectFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json', 'csv', 'txt'],
      );
      if (result == null || result.files.single.path == null) return;

      final content = await File(result.files.single.path!).readAsString();
      List<int> counts = [];

      if (result.files.single.extension == 'json') {
        final decoded = jsonDecode(content);
        if (decoded is List) {
          counts = decoded.map((e) => (e as num).toInt()).toList();
        } else if (decoded is Map && decoded['rows'] is List) {
          counts = (decoded['rows'] as List)
              .map((e) => (e as num).toInt())
              .toList();
        }
      } else {
        // CSV / TXT: "20, 15, 25" veya satır satır sayılar
        final parts = content.split(RegExp(r'[\s,;]+'));
        for (final p in parts) {
          final n = int.tryParse(p.trim());
          if (n != null && n > 0) counts.add(n);
        }
      }

      if (counts.isNotEmpty) {
        widget.onProjectLoaded(counts);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Proje yuklendi: ${counts.length} sira, toplam ${counts.reduce((a, b) => a + b)} panel.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dosya okuma hatasi: $e')),
      );
    }
  }

  void _showFaultDetail(FaultRecord f) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A222D),
        title: Text(
          'Masa ${f.table} • Sira ${f.row} • Panel ${f.panel}',
          style: const TextStyle(fontSize: 15, color: Colors.redAccent),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Olculen Isi: ${f.maxTemp.toStringAsFixed(1)} °C'),
            const SizedBox(height: 6),
            Text('Sicak Bolge: ${f.zone.toUpperCase()}'),
            const SizedBox(height: 6),
            Text(
              'Robot Yonu: ${f.direction == "right" ? "Soldan Saga ->" : "Sagdan Sola <-"}',
            ),
            const SizedBox(height: 10),
            Container(
              height: 110,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFF0D1117),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.redAccent.withOpacity(0.5)),
              ),
              child: f.imagePath != null && File(f.imagePath!).existsSync()
                  ? Image.file(File(f.imagePath!), fit: BoxFit.contain)
                  : const Center(
                      child: Text(
                        'Termal gorsel alani\n(ESP32 verisinden uretilir)',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, color: Colors.white54),
                      ),
                    ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }

  void _showDirectionPicker(int rowNo, int panelNo) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161B22),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Baslangic: Sira $rowNo • Panel $panelNo',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 6),
            const Text(
              'Robot hangi yone hareket edecek?',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE6A23C),
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      widget.onStartPositionSet(rowNo, panelNo, 'left');
                    },
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('SOLA GIT'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE6A23C),
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      widget.onStartPositionSet(rowNo, panelNo, 'right');
                    },
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('SAGA GIT'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A222D),
        title: const Text('Gunluk Verileri Sifirla'),
        content: const Text(
          'Onayla dediginde silmeden once arka planda otomatik .json yedegi alinacak ve gunluk veriler sifirlanacak.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Reddet'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Onayla'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.onResetWithBackup();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Üst Araç Çubuğu
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE6A23C),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                ),
                onPressed: _pickProjectFile,
                icon: const Icon(Icons.upload_file, size: 18),
                label: const Text('Dosya Yukle', style: TextStyle(fontSize: 12)),
              ),
              const SizedBox(width: 10),
              const Text('1 Masa =', style: TextStyle(fontSize: 11)),
              const SizedBox(width: 4),
              DropdownButton<int>(
                value: widget.rowsPerTable,
                items: [1, 2, 3, 4, 5, 6]
                    .map((n) => DropdownMenuItem(value: n, child: Text('$n Sira', style: const TextStyle(fontSize: 12))))
                    .toList(),
                onChanged: (v) {
                  if (v != null) widget.onRowsPerTableChanged(v);
                },
              ),
              const Spacer(),
              Text(
                widget.direction == 'right' ? 'Yon: ->' : 'Yon: <-',
                style: const TextStyle(fontSize: 11, color: Color(0xFFE6A23C)),
              ),
            ],
          ),
        ),

        // Yakınlaştırılabilir Saha Haritası
        Expanded(
          child: InteractiveViewer(
            minScale: 0.35,
            maxScale: 3.5,
            boundaryMargin: const EdgeInsets.all(100),
            child: ListView.builder(
              padding: const EdgeInsets.all(10),
              itemCount: widget.rowPanelCounts.length,
              itemBuilder: (ctx, rIdx) {
                final rowNo = rIdx + 1;
                final tableNo = (rIdx ~/ widget.rowsPerTable) + 1;
                final count = widget.rowPanelCounts[rIdx];

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A222D),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Masa $tableNo • Sira $rowNo ($count panel)',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: List.generate(count, (pIdx) {
                          final panelNo = pIdx + 1;
                          final key = '$rowNo-$panelNo';
                          final fault = widget.faults[key];
                          final isDone = widget.completedPanels.contains(key);
                          final isRobotHere =
                              rowNo == widget.activeRow && panelNo == widget.activePanel;

                          Color cellColor = const Color(0xFF2B3748);
                          if (fault != null) {
                            cellColor = Colors.redAccent;
                          } else if (isDone) {
                            cellColor = Colors.green;
                          } else if (isRobotHere) {
                            cellColor = const Color(0xFFE6A23C);
                          }

                          return GestureDetector(
                            onTap: () {
                              if (fault != null) {
                                _showFaultDetail(fault);
                              } else {
                                widget.onToggleFault(rowNo, panelNo);
                              }
                            },
                            onLongPress: () => _showDirectionPicker(rowNo, panelNo),
                            child: Container(
                              width: 24,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: cellColor,
                                borderRadius: BorderRadius.circular(3),
                                border: isRobotHere
                                    ? Border.all(color: Colors.white, width: 1.5)
                                    : null,
                              ),
                              child: Text(
                                '$panelNo',
                                style: const TextStyle(fontSize: 9, color: Colors.white),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),

        // Haritanın hemen altında: Günlük Verileri Sıfırla
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: const Color(0xFF12171E),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Baslangic & yon: panele basili tut',
                  style: TextStyle(fontSize: 10, color: Colors.white54),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.redAccent),
                  foregroundColor: Colors.redAccent,
                ),
                onPressed: _confirmReset,
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Gunluk Verileri Sifirla', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
