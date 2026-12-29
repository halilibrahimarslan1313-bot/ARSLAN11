import 'package:flutter/material.dart';
import 'models/robot_telemetry.dart';
import 'services/esp32_ws_service.dart';
import 'services/session_store.dart';
import 'screens/map_site_screen.dart';
import 'screens/report_screen.dart';
import 'screens/control_screen.dart';
import 'screens/connection_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VatozVisionApp());
}

class VatozVisionApp extends StatelessWidget {
  const VatozVisionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CİM ENERJİ - VATOZ VISION',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D1117),
        primaryColor: const Color(0xFFE6A23C),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFE6A23C),
          secondary: Colors.greenAccent,
          surface: Color(0xFF1A222D),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF161B22),
          elevation: 0,
        ),
      ),
      home: const MainShell(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final SessionStore _store = SessionStore();
  late final Esp32WsService _wsService;

  int _selectedIndex = 0;
  RobotTelemetry? _telemetry;
  bool _isConnected = false;

  int _rowsPerTable = 2;
  List<int> _rowPanelCounts = [20, 20, 15, 25];
  Set<String> _completedPanels = {};
  Map<String, FaultRecord> _faults = {};
  int _totalScanned = 0;
  int _activeRow = 1;
  int _activePanel = 0;
  String _direction = 'right';

  @override
  void initState() {
    super.initState();
    _wsService = Esp32WsService(
      onTelemetry: _handleTelemetry,
      onStatusChanged: (connected) {
        if (!mounted) return;
        setState(() => _isConnected = connected);
      },
      onSyncData: _handleSyncData,
    );
    _checkSavedSession();
  }

  Future<void> _checkSavedSession() async {
    final hasSession = await _store.hasSavedSession();
    if (!hasSession || !mounted) return;

    final resume = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A222D),
        title: const Text('Yarim Kalan Tarama Bulundu'),
        content: const Text(
          'Onceki oturuma ait panel kayitlari bulundu. Harita kaldigi yerden geri yuklensin mi?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hayir'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE6A23C),
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Devam Et'),
          ),
        ],
      ),
    );

    if (resume == true) {
      final data = await _store.loadSession();
      if (!mounted) return;
      setState(() {
        _rowsPerTable = data['rowsPerTable'] as int;
        _rowPanelCounts = data['rowPanelCounts'] as List<int>;
        _completedPanels = data['completedPanels'] as Set<String>;
        _faults = data['faults'] as Map<String, FaultRecord>;
        _totalScanned = data['totalScanned'] as int;
        _activeRow = data['activeRow'] as int;
        _activePanel = data['activePanel'] as int;
        _direction = data['direction'] as String;
      });
    }
  }

  void _persist() {
    _store.saveSession(
      rowsPerTable: _rowsPerTable,
      rowPanelCounts: _rowPanelCounts,
      completedPanels: _completedPanels,
      faults: _faults,
      totalScanned: _totalScanned,
      activeRow: _activeRow,
      activePanel: _activePanel,
      direction: _direction,
    );
  }

  void _handleTelemetry(RobotTelemetry tel) {
    if (!mounted) return;
    setState(() {
      _telemetry = tel;
      if (tel.row != null && tel.panel != null && tel.panel! > 0) {
        _activeRow = tel.row!;
        _activePanel = tel.panel!;
        final key = '$_activeRow-$_activePanel';
        if (!_completedPanels.contains(key)) {
          _completedPanels.add(key);
          _totalScanned++;
        }
        if (tel.faultDetected == true) {
          final tableNo = ((_activeRow - 1) ~/ _rowsPerTable) + 1;
          _faults[key] = FaultRecord(
            table: tableNo,
            row: _activeRow,
            panel: _activePanel,
            maxTemp: tel.maxTemp ?? 65.0,
            zone: tel.hotZone ?? 'orta',
            direction: _direction,
            timestamp: DateTime.now().toIso8601String(),
          );
        }
        _persist();
      }
    });
  }

  void _handleSyncData(Map<String, dynamic> batch) {
    if (!mounted) return;
    final items = batch['items'];
    if (items is List) {
      setState(() {
        for (final item in items) {
          if (item is Map<String, dynamic>) {
            final r = (item['row'] as num).toInt();
            final p = (item['panel'] as num).toInt();
            final key = '$r-$p';
            if (!_completedPanels.contains(key)) {
              _completedPanels.add(key);
              _totalScanned++;
            }
            if ((item['fault'] as num?)?.toInt() == 1) {
              final tableNo = ((r - 1) ~/ _rowsPerTable) + 1;
              _faults[key] = FaultRecord(
                table: tableNo,
                row: r,
                panel: p,
                maxTemp: (item['maxTemp'] as num?)?.toDouble() ?? 65.0,
                zone: (item['hotZone'] as String?) ?? 'orta',
                direction: _direction,
                timestamp: DateTime.now().toIso8601String(),
              );
            }
          }
        }
        _persist();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Eksik kayitlar SD karttan esitlendi.')),
      );
    }
  }

  Future<void> _resetWithBackup() async {
    final backupFile = await _store.backupToJsonFile({
      'createdAt': DateTime.now().toIso8601String(),
      'rowsPerTable': _rowsPerTable,
      'rowPanelCounts': _rowPanelCounts,
      'completedPanels': _completedPanels.toList(),
      'faults': _faults.values.map((f) => f.toJson()).toList(),
      'totalScanned': _totalScanned,
    });
    await _store.clearSession();
    _wsService.sendResetCount();

    if (!mounted) return;
    setState(() {
      _completedPanels.clear();
      _faults.clear();
      _totalScanned = 0;
      _activeRow = 1;
      _activePanel = 0;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Yedek alindi: ${backupFile.path.split('/').last}')),
    );
  }

  @override
  void dispose() {
    _wsService.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      MapSiteScreen(
        rowsPerTable: _rowsPerTable,
        rowPanelCounts: _rowPanelCounts,
        completedPanels: _completedPanels,
        faults: _faults,
        activeRow: _activeRow,
        activePanel: _activePanel,
        direction: _direction,
        onRowsPerTableChanged: (v) {
          setState(() => _rowsPerTable = v);
          _persist();
        },
        onProjectLoaded: (counts) {
          setState(() => _rowPanelCounts = counts);
          _persist();
        },
        onStartPositionSet: (row, panel, dir) {
          final tableNo = ((row - 1) ~/ _rowsPerTable) + 1;
          setState(() {
            _activeRow = row;
            _activePanel = panel;
            _direction = dir;
          });
          _wsService.sendSetPos(
            table: tableNo,
            row: row,
            panel: panel,
            dir: dir,
          );
          _persist();
        },
        onToggleFault: (row, panel) {
          final key = '$row-$panel';
          final tableNo = ((row - 1) ~/ _rowsPerTable) + 1;
          setState(() {
            _faults[key] = FaultRecord(
              table: tableNo,
              row: row,
              panel: panel,
              maxTemp: 68.5,
              zone: 'orta',
              direction: _direction,
              timestamp: DateTime.now().toIso8601String(),
            );
            _persist();
          });
        },
        onResetWithBackup: _resetWithBackup,
      ),
      ReportScreen(
        totalScanned: _totalScanned,
        faults: _faults,
      ),
      ControlScreen(
        wsService: _wsService,
        telemetry: _telemetry,
        isConnected: _isConnected,
      ),
      ConnectionScreen(
        wsService: _wsService,
        telemetry: _telemetry,
        isConnected: _isConnected,
        onConnectionChanged: () {
          if (mounted) setState(() {});
        },
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'CIM ENERJI',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => _wsService.requestMissingSync(_activeRow, _activePanel),
            icon: const Icon(Icons.sync, size: 16, color: Color(0xFFE6A23C)),
            label: const Text(
              'Esitle (Sync)',
              style: TextStyle(fontSize: 11, color: Color(0xFFE6A23C)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Icon(
              Icons.circle,
              size: 10,
              color: _isConnected ? Colors.greenAccent : Colors.redAccent,
            ),
          ),
        ],
      ),
      body: IndexedStack(index: _selectedIndex, children: screens),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _selectedIndex,
        backgroundColor: const Color(0xFF161B22),
        selectedItemColor: const Color(0xFFE6A23C),
        unselectedItemColor: Colors.white54,
        onTap: (i) => setState(() => _selectedIndex = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.map_outlined), label: 'Harita'),
          BottomNavigationBarItem(icon: Icon(Icons.description_outlined), label: 'Rapor'),
          BottomNavigationBarItem(icon: Icon(Icons.gamepad_outlined), label: 'Kontrol'),
          BottomNavigationBarItem(icon: Icon(Icons.wifi), label: 'Baglanti'),
        ],
      ),
    );
  }
}
