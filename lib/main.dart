import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

const commodities = [
  'Trinscreen',
  'One Step',
  'First Response',
  'STD Q',
  'Self Test',
  'OraQuick',
  'PPT Tubes',
  'DBS Papers',
];

void main() => runApp(const BonchariApp());

class BonchariApp extends StatelessWidget {
  const BonchariApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bonchari RTKs Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B55)),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          isDense: true,
        ),
      ),
      home: const ReportsHome(),
    );
  }
}

class LocalStore {
  static Database? _db;

  static Future<Database> get database async {
    if (_db != null) return _db!;
    final base = await getDatabasesPath();
    _db = await openDatabase(
      p.join(base, 'bonchari_reports.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE reports (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            facility TEXT NOT NULL,
            reportingMonday TEXT NOT NULL,
            mltName TEXT NOT NULL,
            createdAt TEXT NOT NULL,
            payload TEXT NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  static Future<void> save(Map<String, dynamic> report) async {
    final db = await database;
    await db.insert('reports', report);
  }

  static Future<List<Map<String, dynamic>>> all() async {
    final db = await database;
    return db.query('reports', orderBy: 'createdAt DESC');
  }
}

class ReportsHome extends StatefulWidget {
  const ReportsHome({super.key});

  @override
  State<ReportsHome> createState() => _ReportsHomeState();
}

class _ReportsHomeState extends State<ReportsHome> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('BONCHARI RTKs TRACKER'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      ),
      body: _tab == 0 ? const WeeklyReportForm() : const ReportHistory(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (value) => setState(() => _tab = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.edit_note), label: 'New report'),
          NavigationDestination(icon: Icon(Icons.history), label: 'Saved reports'),
        ],
      ),
    );
  }
}

class WeeklyReportForm extends StatefulWidget {
  const WeeklyReportForm({super.key});

  @override
  State<WeeklyReportForm> createState() => _WeeklyReportFormState();
}

class _WeeklyReportFormState extends State<WeeklyReportForm> {
  final _formKey = GlobalKey<FormState>();
  final _facility = TextEditingController();
  final _mlt = TextEditingController();
  DateTime _monday = _previousMonday(DateTime.now());
  final Map<String, Map<String, TextEditingController>> _fields = {};
  bool _saving = false;

  static const fieldLabels = <String, String>{
    'beginningBalance': 'Beginning balance',
    'kemsaReceived': 'Received from KEMSA',
    'positiveAdjustments': 'Positive adjustments',
    'negativeAdjustments': 'Negative adjustments',
    'testsDone': 'Tests done',
    'quantityUsed': 'Quantity used',
    'expired': 'Expired',
    'physicalBalance': 'Physical balance',
    'expiryWithinMonth': 'Expected to expire within 1 month',
    'daysOutOfStock': 'Days out of stock',
  };

  @override
  void initState() {
    super.initState();
    for (final item in commodities) {
      _fields[item] = {
        for (final key in fieldLabels.keys) key: TextEditingController(text: '0')
      };
    }
  }

  static DateTime _previousMonday(DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    final daysSinceMonday = d.weekday - DateTime.monday;
    return d.subtract(Duration(days: daysSinceMonday));
  }

  int _number(String commodity, String key) =>
      int.tryParse(_fields[commodity]![key]!.text.trim()) ?? 0;

  int _expected(String commodity) {
    return _number(commodity, 'beginningBalance') +
        _number(commodity, 'kemsaReceived') +
        _number(commodity, 'positiveAdjustments') -
        _number(commodity, 'negativeAdjustments') -
        _number(commodity, 'quantityUsed') -
        _number(commodity, 'expired');
  }

  Future<void> _chooseMonday() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _monday,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'Select the Monday starting the reporting week',
    );
    if (picked != null) {
      setState(() => _monday = _previousMonday(picked));
    }
  }

  Future<void> _saveReport() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final details = <String, dynamic>{};
      for (final item in commodities) {
        details[item] = {
          for (final key in fieldLabels.keys) key: _number(item, key),
          'expectedBalance': _expected(item),
        };
      }
      await LocalStore.save({
        'facility': _facility.text.trim(),
        'reportingMonday': DateFormat('yyyy-MM-dd').format(_monday),
        'mltName': _mlt.text.trim(),
        'createdAt': DateTime.now().toIso8601String(),
        'payload': jsonEncode(details),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Weekly report saved on this device.')),
      );
      _formKey.currentState!.reset();
      _facility.clear();
      _mlt.clear();
      for (final fields in _fields.values) {
        for (final controller in fields.values) {
          controller.text = '0';
        }
      }
      setState(() => _monday = _previousMonday(DateTime.now()));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save report: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _facility.dispose();
    _mlt.dispose();
    for (final fields in _fields.values) {
      for (final controller in fields.values) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  Widget _numberField(String commodity, String key, String label) {
    return SizedBox(
      width: 230,
      child: TextFormField(
        controller: _fields[commodity]![key],
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          final n = int.tryParse((value ?? '').trim());
          if (n == null || n < 0) return 'Enter a whole number (0 or more)';
          return null;
        },
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Weekly reporting details',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _facility,
                    decoration: const InputDecoration(
                      labelText: 'Facility name',
                      hintText: 'Enter your health facility',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Facility is required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _mlt,
                    decoration: const InputDecoration(labelText: 'MLT name'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'MLT name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _chooseMonday,
                    icon: const Icon(Icons.calendar_month),
                    label: Text('Reporting Monday: ${DateFormat('dd MMM yyyy').format(_monday)}'),
                  ),
                  const Text(
                    'This report covers the previous Monday through Sunday, starting on the selected Monday.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text('Commodity balances',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('Enter quantities for each commodity. Expected balance is calculated automatically.'),
          const SizedBox(height: 8),
          ...commodities.map((commodity) {
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ExpansionTile(
                initiallyExpanded: commodity == commodities.first,
                title: Text(commodity, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Expected balance: ${_expected(commodity)}'),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: fieldLabels.entries.map((entry) =>
                      _numberField(commodity, entry.key, entry.value)).toList(),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Chip(
                      avatar: const Icon(Icons.calculate, size: 18),
                      label: Text('Calculated expected balance: ${_expected(commodity)}'),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _saving ? null : _saveReport,
            icon: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save),
            label: Text(_saving ? 'Saving...' : 'Save weekly report'),
          ),
          const SizedBox(height: 24),
          const Text(
            'Privacy: This starter app does not collect patient names or other patient identifiers.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class ReportHistory extends StatefulWidget {
  const ReportHistory({super.key});

  @override
  State<ReportHistory> createState() => _ReportHistoryState();
}

class _ReportHistoryState extends State<ReportHistory> {
  late Future<List<Map<String, dynamic>>> _reports;

  @override
  void initState() {
    super.initState();
    _reports = LocalStore.all();
  }

  Future<void> _refresh() async {
    setState(() => _reports = LocalStore.all());
    await _reports;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _reports,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Could not load reports: ${snapshot.error}'));
        }
        final reports = snapshot.data ?? [];
        if (reports.isEmpty) {
          return const Center(child: Text('No reports saved on this device yet.'));
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: reports.length,
            itemBuilder: (context, index) {
              final r = reports[index];
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.assignment)),
                  title: Text(r['facility'] as String),
                  subtitle: Text(
                    'MLT: ${r['mltName']}\\nWeek starting: ${r['reportingMonday']}',
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.check_circle_outline),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
