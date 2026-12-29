class RobotTelemetry {
  final int? espOnline;
  final int? frontCountLaser; // 1. Sensör (Sayıcı: 2-7 cm = panel)
  final int? frontLaser;      // 2. Sensör (Kenar/Güvenlik: >=25 cm = boşluk DUR)
  final int? rearLaser;       // Arka emniyet lazeri
  final double? volt;
  final double? amp;          // Zorlanma akımı (ACS712)
  final int? pct;
  final int? table;
  final int? row;
  final int? panel;
  final bool? clean;
  final bool? moving;
  final bool? estop;
  final int? runSec;
  final bool? btsOk;
  final double? maxTemp;      // Tespit edilen max sıcaklık (°C)
  final String? hotZone;      // "ust", "orta", "alt"
  final bool? faultDetected;  // Bu panelde arıza var mı

  RobotTelemetry({
    this.espOnline,
    this.frontCountLaser,
    this.frontLaser,
    this.rearLaser,
    this.volt,
    this.amp,
    this.pct,
    this.table,
    this.row,
    this.panel,
    this.clean,
    this.moving,
    this.estop,
    this.runSec,
    this.btsOk,
    this.maxTemp,
    this.hotZone,
    this.faultDetected,
  });

  factory RobotTelemetry.fromJson(Map<String, dynamic> j) {
    return RobotTelemetry(
      espOnline: (j['esp'] as num?)?.toInt(),
      frontCountLaser: (j['fCount'] as num?)?.toInt(),
      frontLaser: (j['fLaser'] as num?)?.toInt(),
      rearLaser: (j['bLaser'] as num?)?.toInt(),
      volt: (j['volt'] as num?)?.toDouble(),
      amp: (j['amp'] as num?)?.toDouble(),
      pct: (j['pct'] as num?)?.toInt(),
      table: (j['table'] as num?)?.toInt(),
      row: (j['row'] as num?)?.toInt(),
      panel: (j['panel'] as num?)?.toInt(),
      clean: (j['clean'] as num?)?.toInt() == 1,
      moving: (j['moving'] as num?)?.toInt() == 1,
      estop: (j['estop'] as num?)?.toInt() == 1,
      runSec: (j['runSec'] as num?)?.toInt(),
      btsOk: (j['btsOk'] as num?)?.toInt() == 1,
      maxTemp: (j['maxTemp'] as num?)?.toDouble(),
      hotZone: j['hotZone'] as String?,
      faultDetected: (j['fault'] as num?)?.toInt() == 1,
    );
  }
}

class FaultRecord {
  final int table;
  final int row;
  final int panel;
  final double maxTemp;
  final String zone; // ust / orta / alt
  final String direction; // right / left
  final String? imagePath; // yerel diskteki .png yolu
  final String timestamp;

  FaultRecord({
    required this.table,
    required this.row,
    required this.panel,
    required this.maxTemp,
    required this.zone,
    required this.direction,
    this.imagePath,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'table': table,
        'row': row,
        'panel': panel,
        'maxTemp': maxTemp,
        'zone': zone,
        'direction': direction,
        'imagePath': imagePath,
        'timestamp': timestamp,
      };

  factory FaultRecord.fromJson(Map<String, dynamic> j) => FaultRecord(
        table: (j['table'] as num).toInt(),
        row: (j['row'] as num).toInt(),
        panel: (j['panel'] as num).toInt(),
        maxTemp: (j['maxTemp'] as num).toDouble(),
        zone: (j['zone'] as String?) ?? 'orta',
        direction: (j['direction'] as String?) ?? 'right',
        imagePath: j['imagePath'] as String?,
        timestamp: (j['timestamp'] as String?) ?? '',
      );
}
