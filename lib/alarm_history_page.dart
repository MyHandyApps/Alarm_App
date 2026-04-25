import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

const platform = MethodChannel('alarm_c/monitor');

class Alarm {
  final String symbol;
  final double target;
  final String direction;
  final int frequency;
  final String note;
  final String soundType;
  final bool isTriggered;
  final DateTime? triggeredAt;

  Alarm({
    required this.symbol,
    required this.target,
    required this.direction,
    required this.frequency,
    required this.note,
    required this.soundType,
    this.isTriggered = false,
    this.triggeredAt,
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
      };

  factory Alarm.fromJson(Map<String, dynamic> json) => Alarm(
        symbol: json['symbol'] ?? 'BTC',
        target: (json['target'] as num).toDouble(),
        direction: json['direction'] ?? 'Up',
        frequency: json['frequency'] ?? 10,
        note: json['note'] ?? '',
        soundType: json['soundType'] ?? 'Alarm',
        isTriggered: json['isTriggered'] ?? false,
        triggeredAt: json['triggeredAt'] != null ? DateTime.parse(json['triggeredAt']) : null,
      );
}

class AlarmHistoryPage extends StatefulWidget {
  const AlarmHistoryPage({super.key});

  @override
  State<AlarmHistoryPage> createState() => _AlarmHistoryPageState();
}

class _AlarmHistoryPageState extends State<AlarmHistoryPage> {
  List<Alarm> _alarms = [];

  @override
  void initState() {
    super.initState();
    _loadAlarms();
  }

  Future<void> _loadAlarms() async {
    final prefs = await SharedPreferences.getInstance();
    final alarmsJson = prefs.getString('alarms');
    if (alarmsJson != null) {
      final alarmsList = jsonDecode(alarmsJson) as List;
      setState(() {
        _alarms = alarmsList.map((e) => Alarm.fromJson(e)).toList();
      });
    }
  }

  Future<void> _deleteAlarm(int index) async {
    setState(() {
      _alarms.removeAt(index);
    });
    final prefs = await SharedPreferences.getInstance();
    final alarmsJson = jsonEncode(_alarms.map((a) => a.toJson()).toList());
    await prefs.setString('alarms', alarmsJson);
  }

  Future<void> _stopAlarmSound() async {
    try {
      await platform.invokeMethod('stopAlarmSound');
      print('Alarm sound stopped');
    } catch (error) {
      print('Stop sound error: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alarm History'),
      ),
      body: _alarms.isEmpty
          ? const Center(child: Text('No alarms yet'))
          : ListView.builder(
              itemCount: _alarms.length,
              itemBuilder: (context, index) {
                final alarm = _alarms[index];
                return Card(
                  color: alarm.isTriggered ? Colors.green[50] : null,
                  child: ListTile(
                    title: Text(
                      '${alarm.symbol} ${alarm.direction} ${alarm.target} • every ${alarm.frequency}s',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: alarm.isTriggered ? Colors.green[900] : null,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(alarm.note.isNotEmpty
                            ? '${alarm.note} · ${alarm.soundType}'
                            : 'No note · ${alarm.soundType}'),
                        if (alarm.isTriggered && alarm.triggeredAt != null)
                          Text(
                            'Fired at ${alarm.triggeredAt!.toLocal().toString().substring(11, 19)}',
                            style: const TextStyle(color: Colors.green),
                          ),
                      ],
                    ),
                    trailing: IconButton(
                      icon: Icon(alarm.isTriggered ? Icons.stop : Icons.delete),
                      onPressed: alarm.isTriggered
                          ? () => _stopAlarmSound()
                          : () => _deleteAlarm(index),
                    ),
                  ),
                );
              },
            ),
    );
  }
}