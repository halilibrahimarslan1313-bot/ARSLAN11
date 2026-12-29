import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/robot_telemetry.dart';

class SessionStore {
  static const String _keyRowsPerTable = 'rows_per_table';
  static const String _keyRowCounts = 'row_panel_counts';
  static const String _keyCompleted = 'completed_panels';
  static const String _keyFaults = 'fault_records';
  static const String _keyTotalScanned = 'total_scanned';
  static const String _keyActiveRow = 'active_row';
  static const String _keyActivePanel = 'active_panel';
  static const String _keyDirection = 'direction';

  Future<bool> hasSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    final scanned = prefs.getInt(_keyTotalScanned) ?? 0;
    final faults = prefs.getStringList(_keyFaults) ?? [];
    return scanned > 0 || faults.isNotEmpty;
  }

  Future<void> saveSession({
    required int rowsPerTable,
    required List<int> rowPanelCounts,
    required Set<String> completedPanels,
    required Map<String, FaultRecord> faults,
    required int totalScanned,
    required int activeRow,
    required int activePanel,
    required String direction,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyRowsPerTable, rowsPerTable);
    await prefs.setString(_keyRowCounts, jsonEncode(rowPanelCounts));
    await prefs.setStringList(_keyCompleted, completedPanels.toList());
    await prefs.setStringList(
      _keyFaults,
      faults.values.map((f) => jsonEncode(f.toJson())).toList(),
    );
    await prefs.setInt(_keyTotalScanned, totalScanned);
    await prefs.setInt(_keyActiveRow, activeRow);
    await prefs.setInt(_keyActivePanel, activePanel);
    await prefs.setString(_keyDirection, direction);
  }

  Future> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    final countsStr = prefs.getString(_keyRowCounts);
    final List<int> rowCounts = countsStr != null
        ? (jsonDecode(countsStr) as List).map((e) => (e as num).toInt()).toList()
        : [20, 20, 15, 25];

    final faultList = prefs.getStringList(_keyFaults) ?? [];
    final Map<String, FaultRecord> faults = {};
    for (final s in faultList) {
      try {
        final f = FaultRecord.fromJson(jsonDecode(s) as Map<String, dynamic>);
        faults['${f.row}-${f.panel}'] = f;
      } catch (_) {}
    }

    return {
      'rowsPerTable': prefs.getInt(_keyRowsPerTable) ?? 2,
      'rowPanelCounts': rowCounts,
      'completedPanels': (prefs.getStringList(_keyCompleted) ?? []).toSet(),
      'faults': faults,
      'totalScanned': prefs.getInt(_keyTotalScanned) ?? 0,
      'activeRow': prefs.getInt(_keyActiveRow) ?? 1,
      'activePanel': prefs.getInt(_keyActivePanel) ?? 0,
      'direction': prefs.getString(_keyDirection) ?? 'right',
    };
  }

  Future<File> backupToJsonFile(Map<String, dynamic> data) async {
    final dir = await getApplicationDocumentsDirectory();
    final now = DateTime.now();
    final stamp =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}-${now.minute.toString().padLeft(2, '0')}-${now.second.toString().padLeft(2, '0')}';
    final file = File('${dir.path}/cim_enerji_yedek_$stamp.json');
    await file.writeAsString(jsonEncode(data));
    return file;
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyCompleted);
    await prefs.remove(_keyFaults);
    await prefs.remove(_keyTotalScanned);
    await prefs.remove(_keyActiveRow);
    await prefs.remove(_keyActivePanel);
  }
}
