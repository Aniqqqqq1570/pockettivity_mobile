import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_service.dart';

const _ink = Color(0xFF0B0B18);
const _panel = Color(0xFF19192F);
const _panelRaised = Color(0xFF22223B);
const _green = Color(0xFF00D632);
const _blue = Color(0xFF397BFF);
const _red = Color(0xFFFF4D5E);
const _muted = Color(0xFF9696AA);

final _moneyFormat = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp',
  decimalDigits: 0,
);
String _money(num value) => _moneyFormat.format(value);
String _newClientId() =>
    '${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(1 << 32)}';

class _Transaction {
  _Transaction({
    required this.title,
    required this.amount,
    required this.type,
    required this.date,
    this.category = 'Lainnya',
    this.account = 'Tunai',
    this.note = '',
    String? clientId,
    this.remoteId,
    this.isSynced = false,
  }) : clientId = clientId ?? _newClientId();
  final String title;
  final double amount;
  final String type;
  final DateTime date;
  final String category;
  final String account;
  final String note;
  final String clientId;
  final int? remoteId;
  final bool isSynced;

  Map<String, dynamic> toJson() => {
    'title': title,
    'amount': amount,
    'type': type,
    'date': date.toIso8601String(),
    'category': category,
    'account': account,
    'note': note,
    'client_id': clientId,
    'remote_id': remoteId,
    'is_synced': isSynced,
  };

  _Transaction copyWith({
    String? title,
    double? amount,
    String? type,
    DateTime? date,
    String? category,
    String? account,
    String? note,
    String? clientId,
    int? remoteId,
    bool? isSynced,
  }) => _Transaction(
    title: title ?? this.title,
    amount: amount ?? this.amount,
    type: type ?? this.type,
    date: date ?? this.date,
    category: category ?? this.category,
    account: account ?? this.account,
    note: note ?? this.note,
    clientId: clientId ?? this.clientId,
    remoteId: remoteId ?? this.remoteId,
    isSynced: isSynced ?? this.isSynced,
  );

  factory _Transaction.fromJson(Map<String, dynamic> json) => _Transaction(
    title: json['title']?.toString() ?? '',
    amount: (json['amount'] as num).toDouble(),
    type: json['type'] == 'Pemasukan'
        ? 'Pendapatan'
        : json['type'] as String? ?? 'Pengeluaran',
    date: DateTime.parse(json['date'] as String),
    category: json['category']?.toString() ?? 'Lainnya',
    account: json['account']?.toString() ?? 'Tunai',
    note: json['note']?.toString() ?? '',
    clientId: json['client_id'] as String?,
    remoteId: json['remote_id'] is num
        ? (json['remote_id'] as num).toInt()
        : null,
    isSynced: json['is_synced'] == true,
  );
}

class _Asset {
  const _Asset({required this.name, required this.value});
  final String name;
  final double value;
  Map<String, dynamic> toJson() => {'name': name, 'value': value};
  factory _Asset.fromJson(Map<String, dynamic> json) => _Asset(
    name: json['name']?.toString() ?? '',
    value: (json['value'] as num).toDouble(),
  );
}

class PockettivityExperience extends StatefulWidget {
  const PockettivityExperience({super.key, this.api});

  final ApiService? api;

  @override
  State<PockettivityExperience> createState() => _PockettivityExperienceState();
}

class _PockettivityExperienceState extends State<PockettivityExperience>
    with WidgetsBindingObserver {
  late final ApiService _api = widget.api ?? ApiService();
  final List<_Transaction> _transactions = [];
  final List<_Asset> _assets = [];
  final Set<int> _pendingDeleteIds = {};
  SharedPreferences? _preferences;
  ApiUser? _currentUser;
  String? _authNotice;
  String? _syncStatus;
  String _route = 'splash';
  bool _loaded = false;
  bool _syncing = false;
  late final Future<void> _dataLoaded;
  Timer? _autoSyncTimer;
  bool _searching = false;
  String _query = '';
  int _destination = 0;
  int _view = 0;
  int _statsPeriod = 0;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selectedDate = DateTime.now();

  double get _income => _transactions
      .where((item) => item.type == 'Pendapatan')
      .fold(0, (sum, item) => sum + item.amount);
  double get _expense => _transactions
      .where((item) => item.type == 'Pengeluaran')
      .fold(0, (sum, item) => sum + item.amount);
  double get _assetTotal => _assets.fold(0, (sum, item) => sum + item.value);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dataLoaded = _loadData();
    _restoreSession();
    _autoSyncTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted && _currentUser != null && _route == 'app' && !_syncing) {
        _syncTransactions(showFeedback: false);
      }
    });
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (mounted && _route == 'splash') setState(() => _route = 'welcome');
    });
  }

  Future<void> _loadData() async {
    try {
      _preferences = await SharedPreferences.getInstance();
      // Data lama dengan key global sengaja tidak dimuat ke akun mana pun.
      // Nilainya tetap disimpan agar dapat dipulihkan secara manual bila diperlukan.
    } catch (error) {
      debugPrint('Gagal membuka penyimpanan lokal: $error');
    }
    if (mounted) setState(() => _loaded = true);
  }

  Future<void> _loadUserData(ApiUser user) async {
    _preferences ??= await SharedPreferences.getInstance();
    final suffix = 'user_${user.id}';
    _transactions.clear();
    _assets.clear();
    _pendingDeleteIds.clear();

    try {
      final transactionJson = _preferences!.getString('transactions_$suffix');
      final assetJson = _preferences!.getString('assets_$suffix');
      final pendingDeleteJson = _preferences!.getString(
        'pending_transaction_deletes_$suffix',
      );
      if (transactionJson != null) {
        final decoded = jsonDecode(transactionJson) as List<dynamic>;
        _transactions.addAll(
          decoded.map(
            (item) =>
                _Transaction.fromJson(Map<String, dynamic>.from(item as Map)),
          ),
        );
        _transactions.sort((a, b) => b.date.compareTo(a.date));
      }
      if (assetJson != null) {
        final decoded = jsonDecode(assetJson) as List<dynamic>;
        _assets.addAll(
          decoded.map(
            (item) => _Asset.fromJson(Map<String, dynamic>.from(item as Map)),
          ),
        );
      }
      if (pendingDeleteJson != null) {
        final decoded = jsonDecode(pendingDeleteJson) as List<dynamic>;
        _pendingDeleteIds.addAll(
          decoded.whereType<num>().map((id) => id.toInt()),
        );
      }
    } catch (error) {
      debugPrint('Gagal memuat data akun lokal: $error');
    }
    if (mounted) setState(() {});
  }

  Future<void> _saveData() async {
    _preferences ??= await SharedPreferences.getInstance();
    final suffix = 'user_${_currentUser?.id ?? 'guest'}';
    await _preferences!.setString(
      'transactions_$suffix',
      jsonEncode(_transactions.map((item) => item.toJson()).toList()),
    );
    await _preferences!.setString(
      'assets_$suffix',
      jsonEncode(_assets.map((item) => item.toJson()).toList()),
    );
    await _preferences!.setString(
      'pending_transaction_deletes_$suffix',
      jsonEncode(_pendingDeleteIds.toList()),
    );
  }

  Future<void> _restoreSession() async {
    try {
      await _dataLoaded;
      final user = await _api.restoreSession();
      if (user != null && mounted) {
        setState(() {
          _currentUser = user;
          _route = 'app';
          _authNotice = null;
        });
        await _loadUserData(user);
        await _syncTransactions(showFeedback: false);
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.unauthorized) {
        setState(() => _authNotice = 'Sesi berakhir. Silakan masuk kembali.');
      } else {
        setState(() => _syncStatus = error.message);
      }
    } catch (error) {
      debugPrint('Gagal memulihkan sesi: $error');
      if (mounted) {
        setState(() => _syncStatus = 'Sesi online tidak dapat dipulihkan.');
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _currentUser != null) {
      _syncTransactions(showFeedback: false);
    }
  }

  @override
  void dispose() {
    _autoSyncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _onAuthenticated(ApiUser user) async {
    await _dataLoaded;
    if (!mounted) return;
    setState(() {
      _currentUser = user;
      _authNotice = null;
      _route = 'app';
    });
    await _loadUserData(user);
    await _syncTransactions();
  }

  Future<void> _syncTransactions({bool showFeedback = true}) async {
    if (_currentUser == null || _syncing) return;
    setState(() {
      _syncing = true;
      _syncStatus = 'Menyinkronkan transaksi...';
    });
    try {
      for (final id in _pendingDeleteIds.toList()) {
        try {
          await _api.deleteTransaction(id);
        } on ApiException catch (error) {
          if (error.statusCode != 404) rethrow;
        }
        _pendingDeleteIds.remove(id);
        await _saveData();
      }

      for (final local in _transactions.toList()) {
        if (local.type == 'Transfer' || local.isSynced) continue;
        final remote = local.remoteId == null
            ? await _api.createTransaction(
                clientId: local.clientId,
                type: local.type,
                amount: local.amount,
                description: local.title,
                date: local.date,
              )
            : await _api.updateTransaction(
                id: local.remoteId!,
                type: local.type,
                amount: local.amount,
                description: local.title,
                date: local.date,
              );
        final index = _transactions.indexWhere(
          (item) => item.clientId == local.clientId,
        );
        if (index >= 0) {
          setState(() {
            _transactions[index] = _transactions[index].copyWith(
              remoteId: remote.id,
              isSynced: true,
            );
          });
          await _saveData();
        }
      }

      final remoteTransactions = await _api.listTransactions();
      for (final remote in remoteTransactions) {
        if (_pendingDeleteIds.contains(remote.id)) continue;
        final index = _transactions.indexWhere(
          (item) =>
              (remote.clientId != null && item.clientId == remote.clientId) ||
              item.remoteId == remote.id,
        );
        final local = _Transaction(
          title: remote.description,
          amount: remote.amount,
          type: remote.type == 'pemasukan' ? 'Pendapatan' : 'Pengeluaran',
          date: remote.date,
          clientId: remote.clientId,
          remoteId: remote.id,
          isSynced: true,
        );
        setState(() {
          if (index >= 0) {
            _transactions[index] = _transactions[index].copyWith(
              title: remote.description,
              amount: remote.amount,
              type: remote.type == 'pemasukan' ? 'Pendapatan' : 'Pengeluaran',
              date: remote.date,
              remoteId: remote.id,
              isSynced: true,
            );
          } else {
            _transactions.add(local);
          }
          _transactions.sort((a, b) => b.date.compareTo(a.date));
        });
      }
      await _saveData();
      final localOnly = _transactions
          .where((item) => item.type == 'Transfer')
          .length;
      setState(() {
        _syncStatus = localOnly == 0
            ? 'Semua transaksi tersinkron.'
            : '$localOnly transfer tetap tersimpan lokal.';
      });
      if (showFeedback) _message(_syncStatus!);
    } on ApiException catch (error) {
      if (error.unauthorized) {
        setState(() {
          _currentUser = null;
          _route = 'login';
          _authNotice = 'Sesi berakhir. Silakan masuk kembali.';
        });
      }
      setState(() => _syncStatus = error.message);
      if (showFeedback) _message(error.message);
    } catch (error) {
      debugPrint('Sinkronisasi gagal: $error');
      setState(() {
        _syncStatus = 'Gagal menghubungi server. Data lokal tetap aman.';
      });
      if (showFeedback) _message(_syncStatus!);
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  void _enterOffline() => setState(() => _route = 'app');

  @override
  Widget build(BuildContext context) {
    if (_route == 'splash') {
      return const _SplashScreen();
    }
    if (_route == 'welcome') {
      return _WelcomeScreen(
        onLogin: () => setState(() => _route = 'login'),
        onRegister: () => setState(() => _route = 'register'),
        onOffline: _enterOffline,
      );
    }
    if (_route == 'login' || _route == 'register') {
      return _AuthScreen(
        register: _route == 'register',
        api: _api,
        initialMessage: _authNotice,
        onBack: () => setState(() => _route = 'welcome'),
        onSwitch: () =>
            setState(() => _route = _route == 'login' ? 'register' : 'login'),
        onOffline: _enterOffline,
        onAuthenticated: _onAuthenticated,
      );
    }
    if (!_loaded) return const _SplashScreen();
    return _appShell();
  }

  Widget _appShell() {
    final pages = [
      _transactionsPage(),
      _statisticsPage(),
      _assetsPage(),
      _settingsPage(),
    ];
    return Scaffold(
      backgroundColor: _ink,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              children: [
                _header(),
                Expanded(child: pages[_destination]),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: _destination == 0 || _destination == 2
          ? FloatingActionButton(
              backgroundColor: _green,
              foregroundColor: _ink,
              onPressed: _destination == 0
                  ? () => _editTransaction()
                  : () => _editAsset(),
              child: const Icon(Icons.add_rounded, size: 27),
            )
          : null,
      bottomNavigationBar: _BottomNavigation(
        selected: _destination,
        onSelect: (index) => setState(() => _destination = index),
      ),
    );
  }

  Widget _header() => Container(
    height: 55,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: const BoxDecoration(
      color: _panel,
      border: Border(bottom: BorderSide(color: Color(0xFF292941))),
    ),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Menu',
          onPressed: () => setState(() => _destination = 3),
          icon: const Icon(Icons.menu_rounded, size: 21),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 38, height: 40),
        ),
        if (_searching)
          Expanded(
            child: TextField(
              autofocus: true,
              onChanged: (value) => setState(() => _query = value),
              style: const TextStyle(fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'Cari transaksi',
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          )
        else
          const Expanded(
            child: Center(
              child: Text(
                'Pockettivity',
                style: TextStyle(
                  color: _green,
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
            ),
          ),
        IconButton(
          tooltip: _searching ? 'Tutup pencarian' : 'Cari',
          onPressed: () => setState(() {
            _searching = !_searching;
            if (!_searching) _query = '';
            _destination = 0;
          }),
          icon: Icon(
            _searching ? Icons.close_rounded : Icons.search_rounded,
            size: 21,
          ),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 38, height: 40),
        ),
      ],
    ),
  );

  Widget _transactionsPage() => Column(
    children: [
      _monthSelector(),
      _periodSelector(),
      Expanded(
        // Mount only the selected transaction view. Keeping all four views
        // alive caused duplicate Dismissible keys across separate sliver lists.
        child: switch (_view) {
          0 => _dailyView(),
          1 => _calendarView(),
          2 => _monthlyView(),
          _ => _summaryView(),
        },
      ),
    ],
  );

  Widget _monthSelector() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 12, 18, 7),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Bulan sebelumnya',
          visualDensity: VisualDensity.compact,
          onPressed: () => _shiftMonth(-1),
          icon: const Icon(Icons.chevron_left_rounded, color: _green),
        ),
        Expanded(
          child: Text(
            DateFormat('MMMM yyyy', 'id_ID').format(_month),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
        ),
        IconButton(
          tooltip: 'Bulan berikutnya',
          visualDensity: VisualDensity.compact,
          onPressed: () => _shiftMonth(1),
          icon: const Icon(Icons.chevron_right_rounded, color: _green),
        ),
      ],
    ),
  );

  void _shiftMonth(int offset) {
    final nextMonth = DateTime(_month.year, _month.month + offset);
    final lastDay = DateTime(nextMonth.year, nextMonth.month + 1, 0).day;
    setState(() {
      _month = nextMonth;
      _selectedDate = DateTime(
        nextMonth.year,
        nextMonth.month,
        _selectedDate.day.clamp(1, lastDay),
      );
    });
  }

  Widget _periodSelector() {
    const labels = ['Harian', 'Kalender', 'Bulanan', 'Ringkasan'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Row(
        children: List.generate(labels.length, (index) {
          final selected = index == _view;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _view = index),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: selected ? _green : _panel,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  labels[index],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: TextStyle(
                    color: selected ? _ink : _muted,
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  List<_Transaction> get _filteredTransactions {
    final query = _query.trim().toLowerCase();
    return _transactions
        .where(
          (item) =>
              item.date.year == _month.year &&
              item.date.month == _month.month &&
              (query.isEmpty ||
                  item.title.toLowerCase().contains(query) ||
                  item.category.toLowerCase().contains(query) ||
                  item.account.toLowerCase().contains(query)),
        )
        .toList();
  }

  List<_Transaction> _forDate(DateTime date) => _filteredTransactions
      .where(
        (item) =>
            item.date.year == date.year &&
            item.date.month == date.month &&
            item.date.day == date.day,
      )
      .toList();

  Widget _dailyView() {
    final items = _forDate(_selectedDate);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 92),
      children: [
        _overviewStrip(),
        const SizedBox(height: 14),
        Row(
          children: [
            const Text(
              'Transaksi harian',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                  builder: _datePickerTheme,
                );
                if (date != null) {
                  setState(() {
                    _selectedDate = date;
                    _month = DateTime(date.year, date.month);
                  });
                }
              },
              icon: const Icon(Icons.calendar_today_rounded, size: 14),
              label: Text(
                DateFormat('d MMM', 'id_ID').format(_selectedDate),
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ],
        ),
        if (items.isEmpty)
          const _EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Belum ada transaksi',
            detail: 'Catat pemasukan atau pengeluaran pertama kamu.',
          )
        else
          ...items.map(_transactionTile),
      ],
    );
  }

  Widget _overviewStrip() {
    final items = _filteredTransactions;
    final income = items
        .where((item) => item.type == 'Pendapatan')
        .fold(0.0, (sum, item) => sum + item.amount);
    final expense = items
        .where((item) => item.type == 'Pengeluaran')
        .fold(0.0, (sum, item) => sum + item.amount);
    return Row(
      children: [
        _miniSummary('Pendapatan', income, _blue),
        const SizedBox(width: 8),
        _miniSummary('Pengeluaran', expense, _red),
        const SizedBox(width: 8),
        _miniSummary('Total', income - expense, _green),
      ],
    );
  }

  Widget _miniSummary(String label, double amount, Color color) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _muted, fontSize: 10),
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _money(amount),
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _calendarView() {
    final first = DateTime(_month.year, _month.month);
    final offset = (first.weekday + 6) % 7;
    final count =
        ((offset + DateTime(_month.year, _month.month + 1, 0).day + 6) ~/ 7) *
        7;
    const weekdays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 92),
      children: [
        Row(
          children: weekdays
              .map(
                (day) => Expanded(
                  child: Center(
                    child: Text(
                      day,
                      style: const TextStyle(color: _muted, fontSize: 10),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 7),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: count,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: 52,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
          ),
          itemBuilder: (context, index) {
            final day = index - offset + 1;
            final valid =
                day > 0 &&
                day <= DateTime(_month.year, _month.month + 1, 0).day;
            final date = valid
                ? DateTime(_month.year, _month.month, day)
                : null;
            final selected =
                date != null &&
                date.year == _selectedDate.year &&
                date.month == _selectedDate.month &&
                date.day == _selectedDate.day;
            final hasItems = date != null && _forDate(date).isNotEmpty;
            return GestureDetector(
              onTap: date == null
                  ? null
                  : () => setState(() => _selectedDate = date),
              child: Container(
                decoration: BoxDecoration(
                  color: selected ? _green : _panel,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: selected ? _green : const Color(0xFF292941),
                  ),
                ),
                child: valid
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$day',
                            style: TextStyle(
                              color: selected ? _ink : Colors.white,
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              color: hasItems
                                  ? (selected ? _ink : _green)
                                  : Colors.transparent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        Text(
          'Transaksi ${DateFormat('d MMMM', 'id_ID').format(_selectedDate)}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (_forDate(_selectedDate).isEmpty)
          const _EmptyState(
            icon: Icons.event_note_rounded,
            title: 'Tidak ada transaksi',
            detail: 'Tanggal ini masih kosong.',
          )
        else
          ..._forDate(_selectedDate).map(_transactionTile),
      ],
    );
  }

  Widget _monthlyView() {
    final items = _filteredTransactions;
    final income = items
        .where((item) => item.type == 'Pendapatan')
        .fold(0.0, (sum, item) => sum + item.amount);
    final expense = items
        .where((item) => item.type == 'Pengeluaran')
        .fold(0.0, (sum, item) => sum + item.amount);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      children: [
        _largeSummary('Pendapatan', income, _blue, Icons.south_west_rounded),
        const SizedBox(height: 8),
        _largeSummary('Pengeluaran', expense, _red, Icons.north_east_rounded),
        const SizedBox(height: 8),
        _largeSummary(
          'Total bersih',
          income - expense,
          _green,
          Icons.account_balance_wallet_outlined,
        ),
        const SizedBox(height: 18),
        const Text(
          'Aktivitas bulan ini',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (items.isEmpty)
          const _EmptyState(
            icon: Icons.calendar_month_rounded,
            title: 'Belum ada data bulan ini',
            detail: 'Transaksi baru akan muncul di sini.',
          )
        else
          ...items.map(_transactionTile),
      ],
    );
  }

  Widget _summaryView() {
    final all = _transactions
        .where(
          (item) =>
              _query.isEmpty ||
              item.title.toLowerCase().contains(_query.toLowerCase()),
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      children: [
        _largeSummary(
          'Seluruh pendapatan',
          _income,
          _blue,
          Icons.south_west_rounded,
        ),
        const SizedBox(height: 8),
        _largeSummary(
          'Seluruh pengeluaran',
          _expense,
          _red,
          Icons.north_east_rounded,
        ),
        const SizedBox(height: 8),
        _largeSummary(
          'Saldo bersih',
          _income - _expense,
          _green,
          Icons.account_balance_wallet_outlined,
        ),
        const SizedBox(height: 18),
        Text(
          'Semua transaksi  ·  ${all.length}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (all.isEmpty)
          const _EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Belum ada transaksi',
            detail: 'Semua catatanmu akan tampil di sini.',
          )
        else
          ...all.map(_transactionTile),
      ],
    );
  }

  Widget _largeSummary(
    String label,
    double amount,
    Color color,
    IconData icon,
  ) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: _panel,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
        ),
        Text(
          _money(amount),
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );

  Widget _transactionTile(_Transaction item) {
    final income = item.type == 'Pendapatan';
    final transfer = item.type == 'Transfer';
    final color = income
        ? _blue
        : transfer
        ? _green
        : _red;
    return Dismissible(
      key: ObjectKey(item),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 7),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 18),
        decoration: BoxDecoration(
          color: _red,
          borderRadius: BorderRadius.circular(7),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      confirmDismiss: (_) => _confirmDeleteTransaction(item),
      onDismissed: (_) async {
        setState(() {
          _transactions.remove(item);
          if (item.remoteId != null) {
            _pendingDeleteIds.add(item.remoteId!);
          }
        });
        await _saveData();
        if (_currentUser != null) {
          await _syncTransactions(showFeedback: false);
        }
      },
      child: InkWell(
        onTap: () => _editTransaction(item: item),
        borderRadius: BorderRadius.circular(7),
        child: Container(
          margin: const EdgeInsets.only(bottom: 7),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  income
                      ? Icons.south_west_rounded
                      : transfer
                      ? Icons.swap_horiz_rounded
                      : Icons.north_east_rounded,
                  color: color,
                  size: 17,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${item.category} · ${DateFormat('d MMM, HH:mm', 'id_ID').format(item.date)}',
                      style: const TextStyle(color: _muted, fontSize: 10),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${income
                    ? '+'
                    : transfer
                    ? ''
                    : '-'}${_money(item.amount)}',
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<bool> _confirmDeleteTransaction(_Transaction item) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: _panel,
          title: const Text('Hapus transaksi?'),
          content: Text(
            'Catatan "${item.title}" akan dihapus dari perangkat ini.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Hapus'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _editTransaction({_Transaction? item}) async {
    final index = item == null ? -1 : _transactions.indexOf(item);
    final result = await showModalBottomSheet<_Transaction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      builder: (context) => _TransactionForm(item: item),
    );
    if (result == null || !mounted) return;
    final saved = item == null
        ? result
        : result.copyWith(
            clientId: item.clientId,
            remoteId: item.remoteId,
            isSynced: false,
          );
    setState(() {
      if (index >= 0) {
        _transactions[index] = saved;
      } else {
        _transactions.add(saved);
      }
      _transactions.sort((a, b) => b.date.compareTo(a.date));
      _month = DateTime(saved.date.year, saved.date.month);
      _selectedDate = saved.date;
    });
    await _saveData();
    if (_currentUser != null) {
      await _syncTransactions();
    } else if (mounted) {
      _message('Transaksi tersimpan di perangkat ini.');
    }
  }

  Widget _statisticsPage() {
    final now = DateTime.now();
    final cutoff = switch (_statsPeriod) {
      0 => DateTime(now.year, now.month),
      1 => DateTime(now.year, now.month - 2),
      2 => DateTime(now.year),
      _ => null,
    };
    final periodTransactions = _transactions.where((item) {
      if (cutoff == null) return true;
      return !item.date.isBefore(cutoff);
    }).toList();
    final income = periodTransactions
        .where((item) => item.type == 'Pendapatan')
        .fold(0.0, (sum, item) => sum + item.amount);
    final expense = periodTransactions
        .where((item) => item.type == 'Pengeluaran')
        .fold(0.0, (sum, item) => sum + item.amount);
    final maxValue = income > expense ? income : expense;
    const periods = ['Bulan ini', '3 bulan', 'Tahun ini', 'Semua'];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 90),
      children: [
        const Text(
          'Statistik',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'Gambaran arus keuangan',
          style: TextStyle(color: _muted, fontSize: 11),
        ),
        const SizedBox(height: 15),
        Row(
          children: List.generate(periods.length, (index) {
            final selected = _statsPeriod == index;
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _statsPeriod = index),
                child: Container(
                  margin: const EdgeInsets.only(right: 5),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: selected ? _green : _panel,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    periods[index],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: selected ? _ink : _muted,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Arus kas',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 18),
              _chartRow('Pendapatan', income, maxValue, _blue),
              const SizedBox(height: 16),
              _chartRow('Pengeluaran', expense, maxValue, _red),
              const SizedBox(height: 18),
              const Row(
                children: [
                  Icon(Icons.circle, size: 8, color: _blue),
                  SizedBox(width: 6),
                  Text(
                    'Pendapatan',
                    style: TextStyle(color: _muted, fontSize: 10),
                  ),
                  SizedBox(width: 16),
                  Icon(Icons.circle, size: 8, color: _red),
                  SizedBox(width: 6),
                  Text(
                    'Pengeluaran',
                    style: TextStyle(color: _muted, fontSize: 10),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 92,
                height: 92,
                child: CustomPaint(
                  painter: _RingPainter(income: income, expense: expense),
                  child: Center(
                    child: Text(
                      '${periodTransactions.length}\ncatatan',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 10,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _statLine('Pendapatan', income, _blue),
                    const SizedBox(height: 12),
                    _statLine('Pengeluaran', expense, _red),
                    const SizedBox(height: 12),
                    _statLine('Selisih', income - expense, _green),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _largeSummary(
          'Saldo bersih',
          income - expense,
          _green,
          Icons.account_balance_wallet_outlined,
        ),
        if (_transactions.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 18),
            child: _EmptyState(
              icon: Icons.insert_chart_outlined_rounded,
              title: 'Belum ada statistik',
              detail: 'Catat transaksi untuk melihat arus keuangan.',
            ),
          ),
      ],
    );
  }

  Widget _chartRow(String title, double amount, double max, Color color) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
              ),
              Text(
                _money(amount),
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: max <= 0 ? 0 : amount / max,
              minHeight: 8,
              backgroundColor: _panelRaised,
              color: color,
            ),
          ),
        ],
      );

  Widget _statLine(String title, double amount, Color color) => Row(
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 7),
      Expanded(
        child: Text(title, style: const TextStyle(color: _muted, fontSize: 10)),
      ),
      Flexible(
        child: Text(
          _money(amount),
          textAlign: TextAlign.right,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 10,
          ),
        ),
      ),
    ],
  );

  Widget _assetsPage() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 15, 16, 90),
    children: [
      const Text(
        'Aset',
        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      const Text(
        'Ringkasan kekayaan bersih',
        style: TextStyle(color: _muted, fontSize: 11),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          _miniSummary('Aset', _assetTotal, _green),
          const SizedBox(width: 7),
          _miniSummary('Liabilitas', 0, _red),
          const SizedBox(width: 7),
          _miniSummary('Total', _assetTotal, _blue),
        ],
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          const Text(
            'Daftar aset',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          Text(
            '${_assets.length} item',
            style: const TextStyle(color: _muted, fontSize: 10),
          ),
        ],
      ),
      const SizedBox(height: 9),
      if (_assets.isEmpty)
        const _EmptyState(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Belum ada aset',
          detail: 'Tambahkan aset untuk melihat total kekayaanmu.',
        )
      else
        ..._assets.asMap().entries.map(
          (entry) => _assetTile(entry.key, entry.value),
        ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => _editAsset(),
        icon: const Icon(Icons.add_rounded, size: 17),
        label: const Text('Tambah aset'),
        style: OutlinedButton.styleFrom(
          foregroundColor: _green,
          side: const BorderSide(color: _green),
        ),
      ),
    ],
  );

  Widget _assetTile(int index, _Asset asset) => Container(
    margin: const EdgeInsets.only(bottom: 7),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: _panel,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Row(
      children: [
        const Icon(Icons.savings_outlined, color: _green, size: 19),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            asset.name,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        Text(
          _money(asset.value),
          style: const TextStyle(
            color: _green,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        PopupMenuButton<String>(
          color: _panelRaised,
          iconSize: 18,
          onSelected: (value) async {
            if (value == 'edit') {
              await _editAsset(index: index, asset: asset);
            } else {
              setState(() => _assets.removeAt(index));
              await _saveData();
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'edit', child: Text('Ubah')),
            PopupMenuItem(value: 'delete', child: Text('Hapus')),
          ],
        ),
      ],
    ),
  );

  Future<void> _editAsset({int? index, _Asset? asset}) async {
    final result = await showModalBottomSheet<_Asset>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      builder: (context) => _AssetForm(asset: asset),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (index == null) {
        _assets.add(result);
      } else {
        _assets[index] = result;
      }
    });
    await _saveData();
    if (mounted) _message('Aset tersimpan di perangkat ini.');
  }

  Widget _settingsPage() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
    children: [
      const Text(
        'Lainnya',
        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      const Text(
        'Preferensi dan bantuan',
        style: TextStyle(color: _muted, fontSize: 11),
      ),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 21,
              backgroundColor: Color(0x2222D64A),
              child: Icon(Icons.person_outline_rounded, color: _green),
            ),
            SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _currentUser?.name ?? 'Pengguna Pockettivity',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                SizedBox(height: 4),
                Text(
                  _currentUser?.email ??
                      'Mode lokal · data tersimpan di perangkat',
                  style: TextStyle(color: _muted, fontSize: 10),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 17),
      _settingsItem(
        Icons.sync_rounded,
        'Sinkronkan transaksi',
        _syncing
            ? 'Sedang mengirim data...'
            : _currentUser == null
            ? 'Masuk untuk menyimpan transaksi ke akun'
            : _syncStatus ?? 'Income dan expense; transfer tetap lokal',
        _currentUser == null
            ? () => setState(() => _route = 'login')
            : _syncTransactions,
      ),
      _settingsItem(
        Icons.computer_outlined,
        'Hubungkan dengan PC',
        'Sinkronisasi antar perangkat',
        () => _message(
          'Sinkronisasi belum tersedia karena API belum dikonfigurasi.',
        ),
      ),
      _settingsItem(
        Icons.help_outline_rounded,
        'Bantuan',
        'Pertanyaan dan dukungan',
        () => _message('Bantuan Pockettivity'),
      ),
      _settingsItem(
        Icons.chat_bubble_outline_rounded,
        'Masukan',
        'Kirim saran untuk aplikasi',
        () => _message('Terima kasih atas masukannya.'),
      ),
      const SizedBox(height: 16),
      _settingsItem(
        Icons.delete_outline_rounded,
        'Hapus semua data',
        'Hapus transaksi dan aset lokal',
        _deleteAll,
      ),
      if (_currentUser != null)
        _settingsItem(
          Icons.logout_rounded,
          'Keluar dari akun',
          'Data transaksi lokal tetap disimpan',
          _logout,
        ),
      const SizedBox(height: 20),
      const Center(
        child: Text(
          'Pockettivity  ·  1.0.0',
          style: TextStyle(color: _muted, fontSize: 10),
        ),
      ),
    ],
  );

  Widget _settingsItem(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) => InkWell(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          Icon(icon, color: _green, size: 19),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _green,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(color: _muted, fontSize: 10),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: _muted, size: 19),
        ],
      ),
    ),
  );

  Future<void> _deleteAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _panel,
        title: const Text('Hapus semua data?'),
        content: const Text(
          'Transaksi dan aset yang tersimpan di perangkat ini akan dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      setState(() {
        _pendingDeleteIds.addAll(
          _transactions.map((item) => item.remoteId).whereType<int>(),
        );
        _transactions.clear();
        _assets.clear();
      });
      await _saveData();
      if (_currentUser != null) {
        await _syncTransactions();
      }
    }
  }

  Future<void> _logout() async {
    try {
      await _api.logout();
      if (mounted) _message('Kamu telah keluar. Data lokal tetap tersimpan.');
    } on ApiException catch (error) {
      if (mounted) {
        _message(
          'Sesi di perangkat dihapus, tetapi server tidak dapat dijangkau untuk mencabut token: ${error.message}',
        );
      }
    } catch (error) {
      debugPrint('Logout gagal: $error');
      if (mounted) {
        _message('Sesi di perangkat dihapus. Data lokal tetap tersimpan.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _currentUser = null;
          _route = 'welcome';
        });
      }
    }
  }

  Widget _datePickerTheme(BuildContext context, Widget? child) => Theme(
    data: Theme.of(context).copyWith(
      colorScheme: const ColorScheme.dark(
        primary: _green,
        onPrimary: _ink,
        surface: _panel,
      ),
    ),
    child: child!,
  );
  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(text),
      behavior: SnackBarBehavior.floating,
      backgroundColor: _panelRaised,
    ),
  );
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();
  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: _ink,
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _BrandMark(size: 92),
          SizedBox(height: 18),
          Text(
            'Pockettivity',
            style: TextStyle(
              color: _green,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: 6),
          Text('v1.0.0', style: TextStyle(color: _muted, fontSize: 10)),
        ],
      ),
    ),
  );
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: _blue.withValues(alpha: .2),
            borderRadius: BorderRadius.circular(size * .29),
          ),
        ),
        Text(
          'P',
          style: TextStyle(
            color: _blue,
            fontWeight: FontWeight.w900,
            fontSize: size * .72,
            height: 1,
          ),
        ),
        Positioned(
          right: size * .12,
          bottom: size * .12,
          child: Container(
            width: size * .25,
            height: size * .25,
            decoration: const BoxDecoration(
              color: _green,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ],
    ),
  );
}

class _WelcomeScreen extends StatelessWidget {
  const _WelcomeScreen({
    required this.onLogin,
    required this.onRegister,
    required this.onOffline,
  });
  final VoidCallback onLogin;
  final VoidCallback onRegister;
  final VoidCallback onOffline;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _ink,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              children: [
                const Spacer(),
                const _BrandMark(size: 124),
                const SizedBox(height: 32),
                const Text(
                  'Manage your money\nwith pockettivity !!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Semua catatan keuanganmu, tetap dalam kendalimu.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: onLogin,
                    style: FilledButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: _ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                    child: const Text(
                      'Login',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton(
                    onPressed: onRegister,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _green,
                      side: const BorderSide(color: _green),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                    child: const Text('Register'),
                  ),
                ),
                TextButton(
                  onPressed: onOffline,
                  child: const Text(
                    'Lanjutkan tanpa akun',
                    style: TextStyle(color: _muted, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _AuthScreen extends StatefulWidget {
  const _AuthScreen({
    required this.register,
    required this.api,
    required this.onAuthenticated,
    required this.onBack,
    required this.onSwitch,
    required this.onOffline,
    this.initialMessage,
  });
  final bool register;
  final ApiService api;
  final Future<void> Function(ApiUser) onAuthenticated;
  final VoidCallback onBack;
  final VoidCallback onSwitch;
  final VoidCallback onOffline;
  final String? initialMessage;
  @override
  State<_AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<_AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _obscure = true;
  bool _remember = true;
  bool _loading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _errorMessage = widget.initialMessage;
  }

  @override
  void didUpdateWidget(covariant _AuthScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMessage != widget.initialMessage) {
      _errorMessage = widget.initialMessage;
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final register = widget.register;
    return Scaffold(
      backgroundColor: _ink,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ),
                const SizedBox(height: 18),
                const Center(child: _BrandMark(size: 65)),
                const SizedBox(height: 12),
                const Center(
                  child: Text(
                    'Pockettivity',
                    style: TextStyle(
                      color: _green,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  register ? 'Buat akun' : 'Selamat datang kembali',
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  register
                      ? 'Daftar untuk mulai mengelola keuangan.'
                      : 'Masuk ke akun Pockettivity kamu.',
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: _red.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: _red.withValues(alpha: .35)),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(color: _red, fontSize: 11),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      if (register) ...[
                        _input(
                          _name,
                          'Nama',
                          Icons.person_outline_rounded,
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Nama wajib diisi'
                              : null,
                        ),
                        const SizedBox(height: 12),
                      ],
                      _input(
                        _email,
                        'Email',
                        Icons.mail_outline_rounded,
                        keyboard: TextInputType.emailAddress,
                        validator: (value) =>
                            value == null || !value.contains('@')
                            ? 'Masukkan email yang valid'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: _obscure,
                        validator: (value) => value == null || value.length < 6
                            ? 'Kata sandi minimal 6 karakter'
                            : null,
                        decoration:
                            _inputDecoration(
                              'Kata sandi',
                              Icons.lock_outline_rounded,
                            ).copyWith(
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 19,
                                ),
                              ),
                            ),
                      ),
                    ],
                  ),
                ),
                if (!register)
                  Row(
                    children: [
                      Checkbox(
                        value: _remember,
                        activeColor: _green,
                        onChanged: (value) =>
                            setState(() => _remember = value ?? false),
                      ),
                      const Text(
                        'Ingat saya',
                        style: TextStyle(color: _muted, fontSize: 11),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => ScaffoldMessenger.of(context)
                            .showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Pemulihan kata sandi memerlukan layanan backend.',
                                ),
                              ),
                            ),
                        child: const Text(
                          'Lupa sandi?',
                          style: TextStyle(color: _green, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 47,
                  child: FilledButton(
                    onPressed: _loading ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: _ink,
                    ),
                    child: _loading
                        ? const SizedBox(
                            width: 19,
                            height: 19,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _ink,
                            ),
                          )
                        : Text(
                            register ? 'Register' : 'Login',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                const Row(
                  children: [
                    Expanded(child: Divider(color: Color(0xFF34344A))),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        'atau',
                        style: TextStyle(color: _muted, fontSize: 10),
                      ),
                    ),
                    Expanded(child: Divider(color: Color(0xFF34344A))),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: null,
                  icon: const Icon(Icons.g_mobiledata_rounded),
                  label: const Text('Google'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: null,
                  icon: const Icon(Icons.apple_rounded),
                  label: const Text('Apple'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
                Center(
                  child: TextButton(
                    onPressed: widget.onSwitch,
                    child: Text(
                      register
                          ? 'Sudah punya akun? Login'
                          : 'Belum punya akun? Register',
                      style: const TextStyle(color: _green, fontSize: 11),
                    ),
                  ),
                ),
                Center(
                  child: TextButton(
                    onPressed: widget.onOffline,
                    child: const Text(
                      'Gunakan mode lokal tanpa akun',
                      style: TextStyle(color: _muted, fontSize: 11),
                    ),
                  ),
                ),
                const Center(
                  child: Text(
                    'Google dan Apple belum dikonfigurasi',
                    style: TextStyle(color: _muted, fontSize: 9),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _input(
    TextEditingController controller,
    String label,
    IconData icon, {
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboard,
    validator: validator,
    decoration: _inputDecoration(label, icon),
  );

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _loading) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final session = widget.register
          ? await widget.api.register(
              name: _name.text.trim(),
              email: _email.text.trim(),
              password: _password.text,
              passwordConfirmation: _password.text,
            )
          : await widget.api.login(
              email: _email.text.trim(),
              password: _password.text,
            );
      if (mounted) await widget.onAuthenticated(session.user);
    } on ApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } catch (error) {
      debugPrint('Autentikasi gagal: $error');
      if (mounted) {
        setState(() {
          _errorMessage = 'Tidak dapat terhubung atau menyimpan sesi dengan aman. Mode lokal tetap tersedia.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

InputDecoration _inputDecoration(String label, IconData icon) =>
    InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: _muted, fontSize: 12),
      prefixIcon: Icon(icon, color: _muted, size: 19),
      filled: true,
      fillColor: _panel,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: const BorderSide(color: Color(0xFF292941)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: const BorderSide(color: _green),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: const BorderSide(color: _red),
      ),
    );

class _TransactionForm extends StatefulWidget {
  const _TransactionForm({this.item});
  final _Transaction? item;
  @override
  State<_TransactionForm> createState() => _TransactionFormState();
}

class _TransactionFormState extends State<_TransactionForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _amount;
  late final TextEditingController _category;
  late final TextEditingController _account;
  late final TextEditingController _note;
  late String _type;
  late DateTime _date;
  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _title = TextEditingController(text: item?.title ?? '');
    _amount = TextEditingController(
      text: item == null ? '' : item.amount.toStringAsFixed(0),
    );
    _category = TextEditingController(text: item?.category ?? 'Lainnya');
    _account = TextEditingController(text: item?.account ?? 'Tunai');
    _note = TextEditingController(text: item?.note ?? '');
    _type = item?.type ?? 'Pengeluaran';
    _date = item?.date ?? DateTime.now();
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _category.dispose();
    _account.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _muted,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                widget.item == null ? 'Tambah transaksi' : 'Ubah transaksi',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'Pendapatan', label: Text('Pendapatan')),
                  ButtonSegment(
                    value: 'Pengeluaran',
                    label: Text('Pengeluaran'),
                  ),
                  ButtonSegment(value: 'Transfer', label: Text('Transfer')),
                ],
                selected: {_type},
                onSelectionChanged: (value) =>
                    setState(() => _type = value.first),
                style: SegmentedButton.styleFrom(
                  textStyle: const TextStyle(fontSize: 10),
                  selectedBackgroundColor: _green,
                  selectedForegroundColor: _ink,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _title,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Nama transaksi wajib diisi'
                    : null,
                decoration: _inputDecoration(
                  'Nama transaksi',
                  Icons.edit_note_rounded,
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (value) {
                  final amount = _parseAmount(value ?? '');
                  return amount == null || amount <= 0
                      ? 'Masukkan nominal lebih dari nol'
                      : null;
                },
                decoration: _inputDecoration(
                  'Nominal',
                  Icons.payments_outlined,
                ).copyWith(prefixText: 'Rp '),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _category,
                      decoration: _inputDecoration(
                        'Kategori',
                        Icons.category_outlined,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _account,
                      decoration: _inputDecoration(
                        'Akun',
                        Icons.account_balance_outlined,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final selected = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                          builder: (context, child) => Theme(
                            data: Theme.of(context).copyWith(
                              colorScheme: const ColorScheme.dark(
                                primary: _green,
                                onPrimary: _ink,
                                surface: _panel,
                              ),
                            ),
                            child: child!,
                          ),
                        );
                        if (selected != null) {
                          setState(
                            () => _date = DateTime(
                              selected.year,
                              selected.month,
                              selected.day,
                              _date.hour,
                              _date.minute,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 15),
                      label: Text(
                        DateFormat('d MMM yyyy', 'id_ID').format(_date),
                        style: const TextStyle(fontSize: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _note,
                      decoration: _inputDecoration(
                        'Catatan',
                        Icons.notes_rounded,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Batal'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: _green,
                        foregroundColor: _ink,
                      ),
                      child: const Text('Simpan'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _Transaction(
        title: _title.text.trim(),
        amount: _parseAmount(_amount.text)!,
        type: _type,
        date: _date,
        category: _category.text.trim().isEmpty
            ? 'Lainnya'
            : _category.text.trim(),
        account: _account.text.trim().isEmpty ? 'Tunai' : _account.text.trim(),
        note: _note.text.trim(),
      ),
    );
  }
}

double? _parseAmount(String value) => double.tryParse(
  value
      .replaceAll(RegExp(r'[^0-9,.-]'), '')
      .replaceAll('.', '')
      .replaceAll(',', '.'),
);

class _AssetForm extends StatefulWidget {
  const _AssetForm({this.asset});
  final _Asset? asset;
  @override
  State<_AssetForm> createState() => _AssetFormState();
}

class _AssetFormState extends State<_AssetForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _value;
  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.asset?.name ?? '');
    _value = TextEditingController(
      text: widget.asset?.value.toStringAsFixed(0) ?? '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.asset == null ? 'Tambah aset' : 'Ubah aset',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _name,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Nama wajib diisi'
                    : null,
                decoration: _inputDecoration(
                  'Nama aset',
                  Icons.savings_outlined,
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _value,
                keyboardType: TextInputType.number,
                validator: (value) {
                  final amount = _parseAmount(value ?? '');
                  return amount == null || amount <= 0
                      ? 'Masukkan nilai lebih dari nol'
                      : null;
                },
                decoration: _inputDecoration(
                  'Nilai aset',
                  Icons.payments_outlined,
                ).copyWith(prefixText: 'Rp '),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Batal'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        if (!_formKey.currentState!.validate()) return;
                        Navigator.pop(
                          context,
                          _Asset(
                            name: _name.text.trim(),
                            value: _parseAmount(_value.text)!,
                          ),
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: _green,
                        foregroundColor: _ink,
                      ),
                      child: const Text('Simpan'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _BottomNavigation extends StatelessWidget {
  const _BottomNavigation({required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.receipt_long_outlined, 'Transaksi'),
      (Icons.bar_chart_rounded, 'Statistik'),
      (Icons.account_balance_wallet_outlined, 'Aset'),
      (Icons.more_horiz_rounded, 'Lainnya'),
    ];
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: _panel,
          border: Border(top: BorderSide(color: Color(0xFF292941))),
        ),
        height: 66,
        child: Row(
          children: List.generate(items.length, (index) {
            final active = selected == index;
            final (icon, label) = items[index];
            return Expanded(
              child: InkWell(
                onTap: () => onSelect(index),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 170),
                      width: active ? 42 : 34,
                      height: 29,
                      decoration: BoxDecoration(
                        color: active ? _green : Colors.transparent,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        icon,
                        color: active ? _ink : _green,
                        size: 19,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      style: TextStyle(
                        color: active ? _green : _muted,
                        fontSize: 9,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.detail,
  });
  final IconData icon;
  final String title;
  final String detail;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
    child: Column(
      children: [
        Icon(icon, color: _muted, size: 30),
        const SizedBox(height: 9),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _muted, fontSize: 10),
        ),
      ],
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.income, required this.expense});
  final double income;
  final double expense;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawArc(
      rect.deflate(6),
      0,
      6.2832,
      false,
      Paint()
        ..color = _panelRaised
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9,
    );
    final total = income + expense;
    if (total <= 0) return;
    final incomeSweep = 6.2832 * income / total;
    canvas.drawArc(
      rect.deflate(6),
      -1.5708,
      incomeSweep,
      false,
      Paint()
        ..color = _blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawArc(
      rect.deflate(6),
      -1.5708 + incomeSweep,
      6.2832 - incomeSweep,
      false,
      Paint()
        ..color = _red
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.income != income || oldDelegate.expense != expense;
}
