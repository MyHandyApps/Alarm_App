import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:async';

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
        triggeredAt: json['triggeredAt'] != null ? DateTime.parse(json['triggeredAt']) : null,
        created: json['created'] != null ? DateTime.tryParse(json['created']) : null,
        isPaused: json['isPaused'] ?? false,
      );
}

class AlarmHistoryPage extends StatefulWidget {
  const AlarmHistoryPage({super.key});

  @override
  State<AlarmHistoryPage> createState() => _AlarmHistoryPageState();
}

class _AlarmHistoryPageState extends State<AlarmHistoryPage>
    with WidgetsBindingObserver {
  List<Alarm> _alarms = [];
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Take over method channel handler so native callbacks reach this page directly
    platform.setMethodCallHandler(_handleNativeCall);
    _loadAlarms();
    _refreshTimer = Timer.periodic(const Duration(seconds: 2), (_) => _loadAlarms());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    // Release handler — main.dart will re-register after this page pops
    platform.setMethodCallHandler(null);
    super.dispose();
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method == 'alarmTriggered') {
      final args = call.arguments as Map?;
      final symbol = args?['symbol'] as String?;
      final target = (args?['target'] as num?)?.toDouble();
      final now = DateTime.now();
      setState(() {
        _alarms = _alarms.map((alarm) {
          if (!alarm.isTriggered &&
              alarm.symbol == symbol &&
              alarm.target == target) {
            return Alarm(
              symbol: alarm.symbol,
              target: alarm.target,
              direction: alarm.direction,
              frequency: alarm.frequency,
              note: alarm.note,
              soundType: alarm.soundType,
              isTriggered: true,
              triggeredAt: now,
              created: alarm.created,
              isPaused: alarm.isPaused,
            );
          }
          return alarm;
        }).toList();
      });
      // Persist so main.dart also sees the change on reload
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('alarms', jsonEncode(_alarms.map((a) => a.toJson()).toList()));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadAlarms();
    }
  }

  Future<void> _loadAlarms() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // Force fresh read — native may have updated disk directly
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

  Future<void> _pauseAlarm(int index) async {
    final alarm = _alarms[index];
    bool newIsPaused = !alarm.isPaused;
    bool newIsTriggered = alarm.isTriggered ? false : alarm.isTriggered;
    // Always try to stop sound — do NOT gate on isTriggered
    // (state may not have updated yet even though sound is playing)
    try {
      await platform.invokeMethod('stopAlarmSound');
    } catch (error) {
      print('Stop sound error: $error');
    }
    final updated = Alarm(
      symbol: alarm.symbol,
      target: alarm.target,
      direction: alarm.direction,
      frequency: alarm.frequency,
      note: alarm.note,
      soundType: alarm.soundType,
      isTriggered: newIsTriggered,
      triggeredAt: alarm.triggeredAt,
      created: alarm.created,
      isPaused: newIsPaused,
    );
    setState(() {
      _alarms[index] = updated;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('alarms', jsonEncode(_alarms.map((a) => a.toJson()).toList()));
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
                  color: alarm.isTriggered ? Colors.green[200] : null,
                  child: ListTile(
                    title: Text(
                      '${alarm.symbol} ${alarm.direction} ${alarm.target} • every ${alarm.frequency}s',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: alarm.isTriggered ? Colors.green : null,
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
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(alarm.isPaused ? Icons.play_arrow : Icons.pause),
                          onPressed: () => _pauseAlarm(index),
                        ),
                        IconButton(
                          icon: Icon(Icons.delete),
                          onPressed: () => _deleteAlarm(index),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}