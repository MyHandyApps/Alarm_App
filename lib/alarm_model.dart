class Alarm {
  final String symbol;
  final double target;
  final String direction;
  final int frequency;
  final String note;
  final String soundType;
  final bool isTriggered;
  final DateTime? triggeredAt;
  final DateTime? created;
  final bool isPaused;

  Alarm({
    required this.symbol,
    required this.target,
    required this.direction,
    required this.frequency,
    required this.note,
    required this.soundType,
    this.isTriggered = false,
    this.triggeredAt,
    this.created,
    this.isPaused = false,
  });

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'target': target,
        'direction': direction,
        'frequency': frequency,
        'note': note,
        'soundType': soundType,
        'isTriggered': isTriggered,
        'triggeredAt': triggeredAt?.toIso8601String(),
        'created': created?.toIso8601String(),
        'isPaused': isPaused,
      };

  factory Alarm.fromJson(Map<String, dynamic> json) => Alarm(
        symbol: json['symbol'] ?? 'BTC',
        target: (json['target'] as num).toDouble(),
        direction: json['direction'] ?? 'Up',
        frequency: json['frequency'] ?? 10,
        note: json['note'] ?? '',
        soundType: json['soundType'] ?? 'Alarm',
        isTriggered: json['isTriggered'] ?? false,
        triggeredAt: json['triggeredAt'] != null ? DateTime.tryParse(json['triggeredAt']) : null,
        created: json['created'] != null ? DateTime.tryParse(json['created']) : null,
        isPaused: json['isPaused'] ?? false,
      );
}
