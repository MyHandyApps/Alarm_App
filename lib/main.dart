import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:convert';
import 'dart:async';

const platform = MethodChannel('alarm_c/monitor');

class Alarm {
  final double target;
  final String direction;
  final int frequency;
  final String note;
  final String soundType;
  final DateTime created;

  Alarm({
    required this.target,
    required this.direction,
    required this.frequency,
    required this.note,
    required this.soundType,
    required this.created,
  });

  Map<String, dynamic> toJson() => {
        'target': target,
        'direction': direction,
        'frequency': frequency,
        'note': note,
        'soundType': soundType,
        'created': created.toIso8601String(),
      };

  factory Alarm.fromJson(Map<String, dynamic> json) => Alarm(
        target: json['target'],
        direction: json['direction'],
        frequency: json['frequency'],
        note: json['note'],
        soundType: json['soundType'] ?? 'Alarm',
        created: DateTime.parse(json['created']),
      );
}

void main() {
  runApp(const AlarmApp());
}

class AlarmApp extends StatelessWidget {
  const AlarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BTCUSDT Alarm',
      theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
      home: const MonitorPage(),
    );
  }
}

class MonitorPage extends StatefulWidget {
  const MonitorPage({super.key});

  @override
  State<MonitorPage> createState() => _MonitorPageState();
}

class _MonitorPageState extends State<MonitorPage> with WidgetsBindingObserver {
  final _targetController = TextEditingController();
  final _frequencyController = TextEditingController(text: '10');
  final _noteController = TextEditingController();
  String _direction = 'Up';
  double? _livePrice;
  DateTime? _lastChecked;
  List<Alarm> _alarms = [];
  final List<String> _soundOptions = ['Alarm', 'Notification', 'Ringtone'];
  String _selectedSound = 'Alarm';
  Timer? _priceTimer;
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    try {
      await _requestPermissions();
      await _initPrefs();
      _startPriceTimer();
    } catch (e) {
      print('Initialization error: $e');
      _showMessage('Initialization failed: $e');
    }
  }

  Future<void> _requestPermissions() async {
    final permissions = [
      Permission.notification,
    ];
    
    for (final permission in permissions) {
      final status = await permission.request();
      print('Permission ${permission.toString()}: ${status.toString()}');
      if (status.isDenied) {
        print('Permission ${permission.toString()} denied');
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _priceTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _fetchPrice();
    }
  }

  Future<void> _initPrefs() async {
    _prefs = await SharedPreferences.getInstance();
    _loadAlarms();
    if (_alarms.isNotEmpty) {
      _updateService();
    }
  }

  void _loadAlarms() {
    final alarmsJson = _prefs?.getStringList('alarms') ?? [];
    setState(() {
      _alarms = alarmsJson.map((json) => Alarm.fromJson(jsonDecode(json))).toList();
    });
  }

  void _saveAlarms() {
    final alarmsJson = _alarms.map((alarm) => jsonEncode(alarm.toJson())).toList();
    _prefs?.setStringList('alarms', alarmsJson);
  }

  void _startPriceTimer() {
    _priceTimer = Timer.periodic(const Duration(seconds: 5), (_) => _fetchPrice());
    _fetchPrice();
  }

  Future<void> _fetchPrice() async {
    try {
      final response = await platform.invokeMethod('fetchPrice');
      if (response is double) {
        setState(() {
          _livePrice = response;
          _lastChecked = DateTime.now();
        });
      }
    } catch (e) {
      print('Price fetch error: $e');
    }
  }

  Future<void> _startMonitoring() async {
    final target = double.tryParse(_targetController.text);
    final frequency = int.tryParse(_frequencyController.text);
    if (target == null || frequency == null || frequency < 1) {
      _showMessage('Enter valid target and frequency');
      return;
    }
    final alarm = Alarm(
      target: target,
      direction: _direction,
      frequency: frequency,
      note: _noteController.text,
      soundType: _selectedSound,
      created: DateTime.now(),
    );
    setState(() {
      _alarms.add(alarm);
    });
    _saveAlarms();
    _updateService();
    _clearInputs();
  }

  void _clearInputs() {
    _targetController.clear();
    _frequencyController.clear();
    _noteController.clear();
    setState(() {
      _direction = 'Up';
    });
  }

  Future<void> _updateService() async {
    try {
      await platform.invokeMethod('updateAlarms', {
        'alarms': _alarms.map((a) => a.toJson()).toList(),
      });
      print('Service updated with ${_alarms.length} alarms');
    } catch (error) {
      print('Service update error: $error');
      _showMessage('Unable to update service: $error');
    }
  }

  void _deleteAlarm(int index) {
    setState(() {
      _alarms.removeAt(index);
    });
    _saveAlarms();
    _updateService();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Binance BTCUSDT Alarm')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_livePrice != null) ...[
                      Text('Live BTCUSDT: \$${_livePrice!.toStringAsFixed(2)}',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      if (_lastChecked != null)
                        Text('Last checked: ${_lastChecked!.toLocal().toString().substring(11, 19)}',
                            style: const TextStyle(color: Colors.grey)),
                    ] else ...[
                      const SizedBox(height: 48),
                      const Text('Live price unavailable.',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      const Text('If no live price is detected, refresh or reopen the app.',
                          style: TextStyle(color: Colors.grey)),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _fetchPrice,
                        child: const Text('Refresh Price'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _targetController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Target Price', hintText: 'e.g. 30000'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _direction,
              items: const [
                DropdownMenuItem(value: 'Up', child: Text('Up')),
                DropdownMenuItem(value: 'Down', child: Text('Down')),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _direction = value;
                  });
                }
              },
              decoration: const InputDecoration(labelText: 'Direction'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _selectedSound,
              items: _soundOptions
                  .map((sound) => DropdownMenuItem(value: sound, child: Text(sound)))
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _selectedSound = value;
                  });
                }
              },
              decoration: const InputDecoration(labelText: 'Alarm Music'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _frequencyController,
              keyboardType: const TextInputType.numberWithOptions(decimal: false),
              decoration: const InputDecoration(labelText: 'Polling Frequency (seconds)', hintText: '10'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _noteController,
              decoration: const InputDecoration(labelText: 'Note', hintText: 'Optional custom info'),
            ),
            const SizedBox(height: 24),
            ElevatedButton(onPressed: _startMonitoring, child: const Text('Add Alarm')),
            const SizedBox(height: 24),
            const Text('Active Alarms:', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Expanded(
              child: ListView.builder(
                itemCount: _alarms.length,
                itemBuilder: (context, index) {
                  final alarm = _alarms[index];
                  return Card(
                    child: ListTile(
                      title: Text('${alarm.direction} to ${alarm.target} every ${alarm.frequency}s'),
                      subtitle: Text(alarm.note.isNotEmpty
                          ? '${alarm.note} · ${alarm.soundType}'
                          : 'No note · ${alarm.soundType}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete),
                        onPressed: () => _deleteAlarm(index),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
