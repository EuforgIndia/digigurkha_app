import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(const DigigurkhaApp());
}

class DigigurkhaApp extends StatelessWidget {
  const DigigurkhaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Digigurkha',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1565C0),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const SecurityHome(),
    );
  }
}

class EmergencyContact {
  EmergencyContact({
    required this.name,
    required this.phone,
    required this.email,
  });

  final String name;
  final String phone;
  final String email;

  Map<String, dynamic> toJson() => {
    'name': name,
    'phone': phone,
    'email': email,
  };

  factory EmergencyContact.fromJson(Map<String, dynamic> json) {
    return EmergencyContact(
      name: json['name'] as String,
      phone: json['phone'] as String,
      email: json['email'] as String? ?? '',
    );
  }
}

class SecurityEvent {
  SecurityEvent({required this.title, required this.time});

  final String title;
  final DateTime time;

  Map<String, dynamic> toJson() => {
    'title': title,
    'time': time.toIso8601String(),
  };

  factory SecurityEvent.fromJson(Map<String, dynamic> json) {
    return SecurityEvent(
      title: json['title'] as String,
      time: DateTime.parse(json['time'] as String),
    );
  }
}

class SecurityHome extends StatefulWidget {
  const SecurityHome({super.key});

  @override
  State<SecurityHome> createState() => _SecurityHomeState();
}

class _SecurityHomeState extends State<SecurityHome> {
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  bool _armed = false;
  bool _alarmActive = false;
  int _selectedIndex = 0;
  bool _loaded = false;

  final Map<String, bool> _sensors = {
    'Front door': true,
    'Rear door': true,
    'Garage': true,
    'Panic': true,
    'Gas': true,
    'Power': true,
  };

  List<EmergencyContact> _contacts = [];
  List<SecurityEvent> _events = [];

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    await _initializeNotifications();
    await _loadData();
  }

  Future<void> _initializeNotifications() async {
    if (Platform.environment['FLUTTER_TEST'] == 'true') {
      return;
    }
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _notifications.initialize(
      settings: const InitializationSettings(android: android),
    );
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final contactsJson = prefs.getStringList('contacts') ?? [];
    final eventsJson = prefs.getStringList('events') ?? [];
    final contacts = contactsJson
        .map(
          (item) => EmergencyContact.fromJson(
            jsonDecode(item) as Map<String, dynamic>,
          ),
        )
        .toList();
    final events = eventsJson
        .map(
          (item) =>
              SecurityEvent.fromJson(jsonDecode(item) as Map<String, dynamic>),
        )
        .toList();

    setState(() {
      _armed = prefs.getBool('armed') ?? false;
      _alarmActive = prefs.getBool('alarmActive') ?? false;
      _contacts = contacts;
      _events = events;
      _loaded = true;
    });
  }

  Future<void> _saveData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('armed', _armed);
    await prefs.setBool('alarmActive', _alarmActive);
    await prefs.setStringList(
      'contacts',
      _contacts.map((item) => jsonEncode(item.toJson())).toList(),
    );
    await prefs.setStringList(
      'events',
      _events.map((item) => jsonEncode(item.toJson())).toList(),
    );
  }

  void _addEvent(String title) {
    setState(() {
      _events.insert(0, SecurityEvent(title: title, time: DateTime.now()));
      if (_events.length > 200) {
        _events.removeLast();
      }
    });
    _saveData();
  }

  Future<void> _showNotification(String title, String body) async {
    if (Platform.environment['FLUTTER_TEST'] == 'true') {
      return;
    }
    await _notifications.show(
      id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'security_alerts',
          'Security alerts',
          channelDescription: 'Digigurkha security alerts',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }

  Future<void> _sendToContacts(String message) async {
    for (final contact in _contacts) {
      if (contact.phone.isNotEmpty) {
        final uri = Uri(
          scheme: 'sms',
          path: contact.phone,
          queryParameters: {'body': message},
        );
        await launchUrl(uri);
      }
      if (contact.email.isNotEmpty) {
        final uri = Uri(
          scheme: 'mailto',
          path: contact.email,
          queryParameters: {'subject': 'Digigurkha alert', 'body': message},
        );
        await launchUrl(uri);
      }
    }
  }

  Future<void> _callContact(EmergencyContact contact) async {
    final uri = Uri(scheme: 'tel', path: contact.phone);
    await launchUrl(uri);
  }

  void _toggleArmed() {
    setState(() {
      _armed = !_armed;
    });
    final message = _armed
        ? 'Digigurkha system is armed.'
        : 'Digigurkha system is disarmed.';
    _addEvent(message);
    _showNotification('System status', message);
    _sendToContacts(message);
  }

  void _toggleAlarm() {
    setState(() {
      _alarmActive = !_alarmActive;
    });
    final message = _alarmActive
        ? 'Local alarm activated.'
        : 'Local alarm stopped.';
    _addEvent(message);
    _showNotification('Alarm status', message);
  }

  void _triggerTestAlert() {
    const message =
        'Test alert from Digigurkha. This is not an emergency signal.';
    _addEvent('Test alert sent');
    _showNotification('Digigurkha test alert', message);
    _sendToContacts(message);
  }

  void _changeSensor(String name, bool value) {
    setState(() {
      _sensors[name] = value;
    });
    _addEvent('$name ${value ? 'restored' : 'triggered'}');
    if (!value && _armed) {
      final message = '$name triggered while the system was armed.';
      _showNotification('Security alert', message);
      _sendToContacts(message);
    }
  }

  Future<void> _showContactDialog() async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final emailController = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add emergency contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            TextField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone'),
            ),
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (result == true &&
        nameController.text.trim().isNotEmpty &&
        phoneController.text.trim().isNotEmpty) {
      setState(() {
        _contacts.add(
          EmergencyContact(
            name: nameController.text.trim(),
            phone: phoneController.text.trim(),
            email: emailController.text.trim(),
          ),
        );
      });
      _addEvent('Emergency contact ${nameController.text.trim()} added');
      await _saveData();
    }

    nameController.dispose();
    phoneController.dispose();
    emailController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final pages = [
      _buildDashboard(),
      _buildSensors(),
      _buildContacts(),
      _buildHistory(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Digigurkha'),
        actions: [
          IconButton(
            tooltip: 'Test alert',
            onPressed: _triggerTestAlert,
            icon: const Icon(Icons.notification_add_outlined),
          ),
        ],
      ),
      body: SafeArea(child: pages[_selectedIndex]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.sensors_outlined),
            selectedIcon: Icon(Icons.sensors),
            label: 'Sensors',
          ),
          NavigationDestination(
            icon: Icon(Icons.contacts_outlined),
            selectedIcon: Icon(Icons.contacts),
            label: 'Contacts',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
        ],
      ),
    );
  }

  Widget _buildDashboard() {
    final triggered = _sensors.entries.where((entry) => !entry.value).length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: _armed ? const Color(0xFFE3F2FD) : const Color(0xFFFFF3E0),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(
                  _armed ? Icons.shield : Icons.shield_outlined,
                  size: 64,
                  color: _armed ? Colors.blue.shade800 : Colors.orange.shade800,
                ),
                const SizedBox(height: 12),
                Text(
                  _armed ? 'System armed' : 'System disarmed',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _toggleArmed,
                    icon: Icon(_armed ? Icons.lock_open : Icons.lock),
                    label: Text(_armed ? 'Disarm system' : 'Arm system'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _StatusCard(
                title: 'Sensors',
                value: triggered == 0 ? 'All normal' : '$triggered triggered',
                icon: triggered == 0
                    ? Icons.check_circle_outline
                    : Icons.warning_amber,
                color: triggered == 0 ? Colors.green : Colors.red,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatusCard(
                title: 'Local alarm',
                value: _alarmActive ? 'Active' : 'Stopped',
                icon: _alarmActive
                    ? Icons.volume_up
                    : Icons.volume_off_outlined,
                color: _alarmActive ? Colors.red : Colors.grey,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ListTile(
                leading: Icon(Icons.emergency),
                title: Text('Emergency actions'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _toggleAlarm,
                        icon: Icon(_alarmActive ? Icons.stop : Icons.volume_up),
                        label: Text(_alarmActive ? 'Stop alarm' : 'Alarm'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _triggerTestAlert,
                        icon: const Icon(Icons.notifications_active),
                        label: const Text('Test alert'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSensors() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Sensor status', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final entry in _sensors.entries)
          Card(
            child: SwitchListTile(
              secondary: Icon(
                entry.value ? Icons.check_circle_outline : Icons.warning_amber,
                color: entry.value ? Colors.green : Colors.red,
              ),
              title: Text(entry.key),
              subtitle: Text(entry.value ? 'Normal' : 'Triggered'),
              value: entry.value,
              onChanged: (value) => _changeSensor(entry.key, value),
            ),
          ),
      ],
    );
  }

  Widget _buildContacts() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Emergency contacts',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            FilledButton.icon(
              onPressed: _showContactDialog,
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_contacts.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No emergency contacts configured.'),
            ),
          ),
        for (final contact in _contacts)
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(contact.name),
              subtitle: Text(
                contact.email.isEmpty
                    ? contact.phone
                    : '${contact.phone}\n${contact.email}',
              ),
              isThreeLine: contact.email.isNotEmpty,
              trailing: PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'call') {
                    _callContact(contact);
                  } else if (value == 'sms') {
                    launchUrl(
                      Uri(
                        scheme: 'sms',
                        path: contact.phone,
                        queryParameters: {'body': 'Digigurkha emergency alert'},
                      ),
                    );
                  } else if (value == 'delete') {
                    setState(() {
                      _contacts.remove(contact);
                    });
                    _saveData();
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'call', child: Text('Call')),
                  PopupMenuItem(value: 'sms', child: Text('Send SMS')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildHistory() {
    if (_events.isEmpty) {
      return const Center(child: Text('No events recorded yet.'));
    }

    final formatter = DateFormat('dd MMM yyyy, hh:mm a');
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _events.length,
      separatorBuilder: (_, _) => const Divider(),
      itemBuilder: (context, index) {
        final event = _events[index];
        return ListTile(
          leading: const Icon(Icons.event_note),
          title: Text(event.title),
          subtitle: Text(formatter.format(event.time)),
        );
      },
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 8),
            Text(title, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 4),
            Text(value, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
      ),
    );
  }
}
