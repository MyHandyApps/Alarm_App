import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:convert';
import 'dart:async';
import 'alarm_history_page.dart';
import 'alarm_model.dart';
import 'alarm_card.dart';

const platform = MethodChannel('alarm_c/monitor');

void main() {
  runApp(const AlarmApp());
}

class AlarmApp extends StatelessWidget {
  const AlarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Binance BTC/ETH Alarm',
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
  String _selectedSymbol = 'BTC';
  final List<String> _symbolOptions = ['BTC', 'ETH'];
  final List<String> _soundOptions = ['Alarm', 'Notification', 'Ringtone'];
  String _selectedSound = 'Alarm';
  final Map<String, double?> _livePrices = {'BTC': null, 'ETH': null};
  final Map<String, DateTime?> _lastChecked = {'BTC': null, 'ETH': null};
  List<Alarm> _alarms = [];
  Timer? _priceTimer;
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    platform.setMethodCallHandler(_handleNativeCall);
    _initializeApp();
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
              created: alarm.created,
              triggeredAt: now,
              isPaused: alarm.isPaused,
            );
          }
          return alarm;
        }).toList();
      });
      _saveAlarms();
    }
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
      Future.wait([_fetchPrice('BTC'), _fetchPrice('ETH')]);
      _loadAlarms(); // async, fire-and-forget is fine here
    }
  }

  Future<void> _initPrefs() async {
    _prefs = await SharedPreferences.getInstance();
    await _loadAlarms();
    if (_alarms.isNotEmpty) {
      _updateService();
    }
  }

  Future<void> _loadAlarms() async {
    await _prefs?.reload(); // Force fresh read — native may have updated disk directly
    final alarmsJson = _prefs?.getString('alarms');
    if (alarmsJson != null) {
      final alarmsList = jsonDecode(alarmsJson) as List;
      setState(() {
        _alarms = alarmsList.map((e) => Alarm.fromJson(e)).toList();
      });
    }
  }

  void _saveAlarms() {
    final alarmsJson = jsonEncode(_alarms.map((a) => a.toJson()).toList());
    _prefs?.setString('alarms', alarmsJson);
  }

  void _startPriceTimer() {
    _priceTimer = Timer.periodic(const Duration(seconds: 5), (_) => _refreshPrices());
    _refreshPrices();
  }

  Future<void> _refreshPrices() async {
    await Future.wait([_fetchPrice('BTC'), _fetchPrice('ETH')]);
  }

  Future<void> _fetchPrice(String symbol) async {
    try {
      final response = await platform.invokeMethod('fetchPrice', {'symbol': symbol});
      if (response is double) {
        setState(() {
          _livePrices[symbol] = response;
          _lastChecked[symbol] = DateTime.now();
        });
      }
    } catch (e) {
      print('Price fetch error for $symbol: $e');
      _showMessage('Price fetch error for $symbol: $e');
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
      symbol: _selectedSymbol,
      target: target,
      direction: _direction,
      frequency: frequency,
      note: _noteController.text,
      soundType: _selectedSound,
      isTriggered: false,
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

  Future<void> _stopAlarmSound() async {
    try {
      await platform.invokeMethod('stopAlarmSound');
      print('Alarm sound stopped');
    } catch (error) {
      print('Stop sound error: $error');
    }
  }

  Widget _buildPriceCard(String symbol) {
    final price = _livePrices[symbol];
    final lastChecked = _lastChecked[symbol];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Live $symbol USDT', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (price != null) ...[
              Text('\$${price.toStringAsFixed(2)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              if (lastChecked != null)
                Text('Last checked: ${lastChecked.toLocal().toString().substring(11, 19)}', style: const TextStyle(color: Colors.grey)),
            ] else ...[
              const SizedBox(height: 32),
              const Text('Live price unavailable.', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              const Text('Refresh or reopen the app to retry.', style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: () => _fetchPrice(symbol), child: const Text('Refresh')),
            ],
          ],
        ),
      ),
    );
  }

  void _deleteAlarm(int index) {
    setState(() {
      _alarms.removeAt(index);
    });
    _saveAlarms();
    _updateService();
  }

  Future<void> _pauseAlarm(int index) async {
    final alarm = _alarms[index];
    bool newIsPaused = !alarm.isPaused;
    bool newIsTriggered = alarm.isTriggered ? false : alarm.isTriggered;
    await _stopAlarmSound();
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
    _saveAlarms();
    _updateService();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final activeAlarmEntries = _alarms
        .asMap()
        .entries
        .where((entry) => entry.value.isTriggered && !entry.value.isPaused)
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Binance BTC/ETH Alarm')),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (activeAlarmEntries.isNotEmpty) ...[
                Text(
                  '🚨 Ringing Alarm${activeAlarmEntries.length > 1 ? 's' : ''}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
                const SizedBox(height: 8),
                ...activeAlarmEntries.map((entry) {
                  final index = entry.key;
                  final alarm = entry.value;
                  return AlarmCard(
                    alarm: alarm,
                    onPause: () => _pauseAlarm(index),
                    onDelete: () => _deleteAlarm(index),
                  );
                }),
                const SizedBox(height: 16),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildPriceCard('BTC')),
                  const SizedBox(width: 12),
                  Expanded(child: _buildPriceCard('ETH')),
                ],
              ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _targetController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Target Price', hintText: 'e.g. 30000'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _selectedSymbol,
              items: _symbolOptions
                  .map((symbol) => DropdownMenuItem(value: symbol, child: Text(symbol)))
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _selectedSymbol = value;
                  });
                }
              },
              decoration: const InputDecoration(labelText: 'Symbol'),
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
            ElevatedButton.icon(
              onPressed: _startMonitoring,
              icon: const Icon(Icons.add_alarm),
              label: const Text('Add Alarm'),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AlarmHistoryPage()),
              ).then((_) {
                // Re-register handler after history page releases it
                platform.setMethodCallHandler(_handleNativeCall);
                _loadAlarms();
              }),
              icon: const Icon(Icons.history),
              label: const Text('View Alarm History'),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
