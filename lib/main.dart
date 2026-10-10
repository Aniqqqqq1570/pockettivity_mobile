import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  runApp(const PockettivityApp());
}

const Color bgDark = Color(0xFF101827);
const Color bgCard = Color(0xFF1B2333);
const Color bgSoft = Color(0xFF232E45);
const Color green = Color(0xFF7AE7A1);
const Color greenDeep = Color(0xFF40C980);
const Color purple = Color(0xFF8D7CFF);
const Color red = Color(0xFFFF7A91);
const Color muted = Color(0xFF9DA9C4);
const Color lightBg = Color(0xFFF3F6FB);
const Color lightCard = Color(0xFFFFFFFF);

class PockettivityApp extends StatefulWidget {
  const PockettivityApp({super.key});

  @override
  State<PockettivityApp> createState() => _PockettivityAppState();
}

class _PockettivityAppState extends State<PockettivityApp> {
  bool _darkMode = true;
  late SharedPreferences _prefs;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    _prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _darkMode = _prefs.getBool('theme_dark') ?? true;
    });
  }

  Future<void> _saveTheme(bool value) async {
    await _prefs.setBool('theme_dark', value);
    if (mounted) {
      setState(() {
        _darkMode = value;
      });
    }
  }

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: isDark ? bgDark : lightBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: greenDeep,
        brightness: brightness,
      ),
      cardColor: isDark ? bgCard : lightCard,
      fontFamily: 'Arial',
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? bgDark : lightBg,
        foregroundColor: isDark ? Colors.white : Colors.black87,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pockettivity',
      debugShowCheckedModeBanner: false,
      themeMode: _darkMode ? ThemeMode.dark : ThemeMode.light,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: MainPage(
        darkMode: _darkMode,
        onThemeChanged: _saveTheme,
      ),
    );
  }
}

class TransactionItem {
  final String id;
  final String title;
  final String category;
  final double amount;
  final bool income;
  final DateTime date;
  final String? note;

  TransactionItem({
    required this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.income,
    required this.date,
    this.note,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'amount': amount,
        'income': income,
        'date': date.toIso8601String(),
        'note': note ?? '',
      };

  factory TransactionItem.fromJson(Map<String, dynamic> json) {
    final amount = (json['amount'] is num) ? (json['amount'] as num).toDouble() : 0.0;
    final dateString = json['date'] as String? ?? DateTime.now().toIso8601String();
    return TransactionItem(
      id: json['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: json['title']?.toString() ?? 'Transaksi',
      category: json['category']?.toString() ?? 'Lainnya',
      amount: amount,
      income: json['income'] == true,
      date: DateTime.tryParse(dateString) ?? DateTime.now(),
      note: json['note']?.toString(),
    );
  }
}

class AssetItem {
  final String id;
  final String name;
  final String type;
  final double value;
  final DateTime date;
  final String? note;

  AssetItem({
    required this.id,
    required this.name,
    required this.type,
    required this.value,
    required this.date,
    this.note,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'value': value,
        'date': date.toIso8601String(),
        'note': note ?? '',
      };

  factory AssetItem.fromJson(Map<String, dynamic> json) {
    final value = (json['value'] is num) ? (json['value'] as num).toDouble() : 0.0;
    final dateString = json['date'] as String? ?? DateTime.now().toIso8601String();
    return AssetItem(
      id: json['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: json['name']?.toString() ?? 'Aset',
      type: json['type']?.toString() ?? 'Lainnya',
      value: value,
      date: DateTime.tryParse(dateString) ?? DateTime.now(),
      note: json['note']?.toString(),
    );
  }
}

class MainPage extends StatefulWidget {
  final bool darkMode;
  final ValueChanged<bool> onThemeChanged;

  const MainPage({
    super.key,
    required this.darkMode,
    required this.onThemeChanged,
  });

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int selectedPage = 0;
  int selectedTab = 0;
  DateTime selectedMonth = DateTime.now();
  bool _isLoaded = false;

  late SharedPreferences _prefs;
  final List<TransactionItem> transactions = [];
  final List<AssetItem> assets = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    _prefs = await SharedPreferences.getInstance();
    final savedTransactions = _prefs.getStringList('transactions') ?? const [];
    final savedAssets = _prefs.getStringList('assets') ?? const [];

    transactions
      ..clear()
      ..addAll(savedTransactions
          .map((value) {
            try {
              final map = jsonDecode(value);
              if (map is Map<String, dynamic>) {
                return TransactionItem.fromJson(map);
              }
            } catch (_) {}
            return null;
          })
          .whereType<TransactionItem>()
          .toList());

    assets
      ..clear()
      ..addAll(savedAssets
          .map((value) {
            try {
              final map = jsonDecode(value);
              if (map is Map<String, dynamic>) {
                return AssetItem.fromJson(map);
              }
            } catch (_) {}
            return null;
          })
          .whereType<AssetItem>()
          .toList());

    if (mounted) {
      setState(() {
        _isLoaded = true;
      });
    }
  }

  Future<void> _saveTransactions() async {
    final encoded = transactions.map((item) => jsonEncode(item.toJson())).toList();
    await _prefs.setStringList('transactions', encoded);
  }

  Future<void> _saveAssets() async {
    final encoded = assets.map((item) => jsonEncode(item.toJson())).toList();
    await _prefs.setStringList('assets', encoded);
  }

  List<TransactionItem> get monthTransactions {
    return transactions
        .where((item) =>
            item.date.year == selectedMonth.year && item.date.month == selectedMonth.month)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  double get incomeTotal => monthTransactions
      .where((item) => item.income)
      .fold(0.0, (sum, item) => sum + item.amount);

  double get expenseTotal => monthTransactions
      .where((item) => !item.income)
      .fold(0.0, (sum, item) => sum + item.amount);

  double get balance => incomeTotal - expenseTotal;

  double get totalAssetValue => assets.fold(0.0, (sum, item) => sum + item.value);

  String rupiah(double value) => NumberFormat.currency(
        locale: 'id_ID',
        symbol: 'Rp ',
        decimalDigits: 0,
      ).format(value);

  void changeMonth(int offset) {
    setState(() {
      selectedMonth = DateTime(selectedMonth.year, selectedMonth.month + offset, 1);
    });
  }

  Future<void> showTransactionDialog({TransactionItem? existing}) async {
    final titleController = TextEditingController(text: existing?.title ?? '');
    final amountController = TextEditingController(
      text: existing == null ? '' : existing.amount.toStringAsFixed(0),
    );
    final noteController = TextEditingController(text: existing?.note ?? '');
    final formKey = GlobalKey<FormState>();

    String category = existing?.category ?? 'Makanan';
    bool income = existing?.income ?? false;
    DateTime date = existing?.date ?? DateTime.now();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: widget.darkMode ? bgCard : lightCard,
              title: Text(existing == null ? 'Tambah transaksi' : 'Edit transaksi'),
              content: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: titleController,
                        style: TextStyle(color: widget.darkMode ? Colors.white : Colors.black87),
                        decoration: const InputDecoration(labelText: 'Nama transaksi'),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Nama transaksi wajib diisi';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: amountController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: widget.darkMode ? Colors.white : Colors.black87),
                        decoration: const InputDecoration(labelText: 'Nominal'),
                        validator: (value) {
                          final clean = (value ?? '').replaceAll('.', '').replaceAll(',', '.');
                          final parsed = double.tryParse(clean);
                          if (parsed == null || parsed <= 0) {
                            return 'Nominal harus lebih dari 0';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: category,
                        decoration: const InputDecoration(labelText: 'Kategori'),
                        items: const [
                          DropdownMenuItem(value: 'Makanan', child: Text('Makanan')),
                          DropdownMenuItem(value: 'Transportasi', child: Text('Transportasi')),
                          DropdownMenuItem(value: 'Belanja', child: Text('Belanja')),
                          DropdownMenuItem(value: 'Tagihan', child: Text('Tagihan')),
                          DropdownMenuItem(value: 'Pendidikan', child: Text('Pendidikan')),
                          DropdownMenuItem(value: 'Lainnya', child: Text('Lainnya')),
                        ],
                        onChanged: (value) => setDialogState(() => category = value ?? 'Lainnya'),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<bool>(
                        initialValue: income,
                        decoration: const InputDecoration(labelText: 'Jenis transaksi'),
                        items: const [
                          DropdownMenuItem(value: true, child: Text('Pemasukan')),
                          DropdownMenuItem(value: false, child: Text('Pengeluaran')),
                        ],
                        onChanged: (value) => setDialogState(() => income = value ?? false),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: noteController,
                        maxLines: 2,
                        style: TextStyle(color: widget.darkMode ? Colors.white : Colors.black87),
                        decoration: const InputDecoration(labelText: 'Catatan (opsional)'),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final selected = await showDatePicker(
                              context: context,
                              initialDate: date,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100),
                            );
                            if (selected != null) {
                              setDialogState(() => date = selected);
                            }
                          },
                          icon: const Icon(Icons.calendar_month_outlined),
                          label: Text(DateFormat('dd MMM yyyy', 'id_ID').format(date)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!formKey.currentState!.validate()) return;

                    final cleanAmount = amountController.text
                        .replaceAll('.', '')
                        .replaceAll(',', '.');
                    final amountValue = double.tryParse(cleanAmount);
                    if (amountValue == null || amountValue <= 0) return;

                    final finalItem = TransactionItem(
                      id: existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
                      title: titleController.text.trim(),
                      category: category,
                      amount: amountValue,
                      income: income,
                      date: date,
                      note: noteController.text.trim().isEmpty ? null : noteController.text.trim(),
                    );

                    setState(() {
                      if (existing == null) {
                        transactions.add(finalItem);
                      } else {
                        final index = transactions.indexWhere((item) => item.id == existing.id);
                        if (index >= 0) {
                          transactions[index] = finalItem;
                        }
                      }
                      selectedMonth = DateTime(date.year, date.month, 1);
                    });

                    _saveTransactions();
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> showAssetDialog({AssetItem? existing}) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final valueController = TextEditingController(
      text: existing == null ? '' : existing.value.toStringAsFixed(0),
    );
    final noteController = TextEditingController(text: existing?.note ?? '');
    final formKey = GlobalKey<FormState>();

    String type = existing?.type ?? 'Tabungan';
    DateTime date = existing?.date ?? DateTime.now();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: widget.darkMode ? bgCard : lightCard,
              title: Text(existing == null ? 'Tambah aset' : 'Edit aset'),
              content: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: nameController,
                        style: TextStyle(color: widget.darkMode ? Colors.white : Colors.black87),
                        decoration: const InputDecoration(labelText: 'Nama aset'),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Nama aset wajib diisi';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: type,
                        decoration: const InputDecoration(labelText: 'Jenis aset'),
                        items: const [
                          DropdownMenuItem(value: 'Tabungan', child: Text('Tabungan')),
                          DropdownMenuItem(value: 'Uang Tunai', child: Text('Uang Tunai')),
                          DropdownMenuItem(value: 'Investasi', child: Text('Investasi')),
                          DropdownMenuItem(value: 'Lainnya', child: Text('Lainnya')),
                        ],
                        onChanged: (value) => setDialogState(() => type = value ?? 'Lainnya'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: valueController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: widget.darkMode ? Colors.white : Colors.black87),
                        decoration: const InputDecoration(labelText: 'Nilai aset'),
                        validator: (value) {
                          final clean = (value ?? '').replaceAll('.', '').replaceAll(',', '.');
                          final parsed = double.tryParse(clean);
                          if (parsed == null || parsed <= 0) {
                            return 'Nilai aset harus lebih dari 0';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: noteController,
                        maxLines: 2,
                        style: TextStyle(color: widget.darkMode ? Colors.white : Colors.black87),
                        decoration: const InputDecoration(labelText: 'Catatan (opsional)'),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final selected = await showDatePicker(
                              context: context,
                              initialDate: date,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100),
                            );
                            if (selected != null) {
                              setDialogState(() => date = selected);
                            }
                          },
                          icon: const Icon(Icons.calendar_month_outlined),
                          label: Text(DateFormat('dd MMM yyyy', 'id_ID').format(date)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!formKey.currentState!.validate()) return;
                    final rawValue = valueController.text
                        .replaceAll('.', '')
                        .replaceAll(',', '.');
                    final value = double.tryParse(rawValue);
                    if (value == null || value <= 0) return;

                    final finalAsset = AssetItem(
                      id: existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
                      name: nameController.text.trim(),
                      type: type,
                      value: value,
                      date: date,
                      note: noteController.text.trim().isEmpty ? null : noteController.text.trim(),
                    );

                    setState(() {
                      if (existing == null) {
                        assets.add(finalAsset);
                      } else {
                        final index = assets.indexWhere((item) => item.id == existing.id);
                        if (index >= 0) {
                          assets[index] = finalAsset;
                        }
                      }
                    });

                    _saveAssets();
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void deleteTransaction(TransactionItem item) {
    setState(() {
      transactions.removeWhere((entry) => entry.id == item.id);
    });
    _saveTransactions();
  }

  void deleteAsset(AssetItem item) {
    setState(() {
      assets.removeWhere((entry) => entry.id == item.id);
    });
    _saveAssets();
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      bookPage(),
      statisticsPage(),
      assetsPage(),
      settingsPage(),
    ];

    final isDark = widget.darkMode;
    final background = isDark ? bgDark : lightBg;
    final navColor = isDark ? bgSoft : Colors.white;
    final textPrimary = isDark ? Colors.white : Colors.black87;
    final textSecondary = isDark ? muted : const Color(0xFF5D697E);

    if (!_isLoaded) {
      return Scaffold(
        backgroundColor: background,
        body: const Center(child: CircularProgressIndicator(color: greenDeep)),
      );
    }

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SizedBox(
              width: double.infinity,
              height: double.infinity,
              child: IndexedStack(
                index: selectedPage,
                children: pages,
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showTransactionDialog(),
        backgroundColor: green,
        foregroundColor: Colors.black87,
        child: const Icon(Icons.add),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 560),
            height: 74,
            decoration: BoxDecoration(
              color: navColor,
              border: Border(
                top: BorderSide(
                  color: isDark ? const Color(0xFF2A3143) : const Color(0xFFE1E7F2),
                ),
              ),
            ),
            child: Row(
              children: [
                navItem(Icons.account_balance_wallet_outlined, 'Buku', 0, isDark, textPrimary, textSecondary),
                navItem(Icons.bar_chart_rounded, 'Statistik', 1, isDark, textPrimary, textSecondary),
                navItem(Icons.savings_outlined, 'Aset', 2, isDark, textPrimary, textSecondary),
                navItem(Icons.more_horiz, 'Lainnya', 3, isDark, textPrimary, textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget navItem(
    IconData icon,
    String label,
    int index,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    final active = selectedPage == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => selectedPage = index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: active ? greenDeep : textSecondary, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: active ? greenDeep : textSecondary,
                fontWeight: active ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget pageShell({
    required String title,
    required Widget child,
    Widget? trailing,
  }) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: widget.darkMode ? Colors.white : Colors.black87,
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              trailing ?? const SizedBox(width: 0, height: 0),
            ],
          ),
        ),
        Expanded(child: child),
      ],
    );
  }

  Widget bookPage() {
    return pageShell(
      title: 'Buku',
      trailing: IconButton(
        onPressed: () => setState(() => selectedPage = 3),
        icon: Icon(Icons.tune_rounded, color: widget.darkMode ? muted : Colors.grey[700]),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        children: [
          monthSelector(),
          const SizedBox(height: 16),
          balanceCard(),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: summaryCard(
                  title: 'Pemasukan',
                  value: incomeTotal,
                  color: green,
                  icon: Icons.south_west,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: summaryCard(
                  title: 'Pengeluaran',
                  value: expenseTotal,
                  color: red,
                  icon: Icons.north_east,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Transaksi',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: widget.darkMode ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => selectedTab = 0),
                child: const Text('Lihat semua'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              tabChip('Harian', 0),
              tabChip('Kalender', 1),
              tabChip('Bulanan', 2),
              tabChip('Ringkasan', 3),
            ],
          ),
          const SizedBox(height: 14),
          if (selectedTab == 0) transactionList(monthTransactions),
          if (selectedTab == 1) calendarView(),
          if (selectedTab == 2) monthlyView(),
          if (selectedTab == 3) summaryView(),
        ],
      ),
    );
  }

  Widget monthSelector() {
    final isDark = widget.darkMode;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: isDark ? bgCard : lightCard,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () => changeMonth(-1),
            icon: Icon(Icons.chevron_left, color: isDark ? Colors.white70 : Colors.black87),
          ),
          Expanded(
            child: Text(
              DateFormat('MMMM yyyy', 'id_ID').format(selectedMonth),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
          IconButton(
            onPressed: () => changeMonth(1),
            icon: Icon(Icons.chevron_right, color: isDark ? Colors.white70 : Colors.black87),
          ),
        ],
      ),
    );
  }

  Widget balanceCard() {
    final isDark = widget.darkMode;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF2A3555), const Color(0xFF1E2D43)]
              : [const Color(0xFFEDF5FF), const Color(0xFFE8F4F1)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: isDark ? const Color(0xFF3D4A68) : const Color(0xFFD9E3F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total saldo',
            style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black54,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              rupiah(balance),
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: greenDeep,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Icon(Icons.account_balance_wallet_outlined, color: greenDeep, size: 18),
              const SizedBox(width: 8),
              Text(
                '${monthTransactions.length} transaksi bulan ini',
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget summaryCard({
    required String title,
    required double value,
    required Color color,
    required IconData icon,
  }) {
    final isDark = widget.darkMode;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: isDark ? bgCard : lightCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: isDark ? const Color(0xFF2E384D) : const Color(0xFFE5EAF3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(color: isDark ? muted : Colors.black54, fontSize: 12),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              rupiah(value),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: color,
                fontSize: 17,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget tabChip(String label, int index) {
    final active = selectedTab == index;
    return ChoiceChip(
      label: Text(label),
      selected: active,
      onSelected: (_) => setState(() => selectedTab = index),
      selectedColor: green,
      backgroundColor: widget.darkMode ? bgCard : lightCard,
      labelStyle: TextStyle(
        color: active ? Colors.black87 : (widget.darkMode ? Colors.white70 : Colors.black87),
        fontSize: 12,
        fontWeight: active ? FontWeight.bold : FontWeight.normal,
      ),
      side: BorderSide(color: active ? green : const Color(0xFF343449)),
    );
  }

  Widget transactionList(List<TransactionItem> items) {
    if (items.isEmpty) {
      return emptyState(
        'Belum ada transaksi',
        'Tekan tombol + untuk menambahkan transaksi baru.',
      );
    }

    return Column(
      children: items.map((item) {
        final amountText = '${item.income ? '+' : '-'}${rupiah(item.amount)}';
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: widget.darkMode ? bgCard : lightCard,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: (item.income ? green : red).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    item.income ? Icons.south_west : categoryIcon(item.category),
                    color: item.income ? greenDeep : red,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: widget.darkMode ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item.category} • ${DateFormat('dd MMM yyyy', 'id_ID').format(item.date)}',
                        style: const TextStyle(color: muted, fontSize: 11),
                      ),
                      if ((item.note ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          item.note ?? '',
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      amountText,
                      style: TextStyle(
                        color: item.income ? greenDeep : red,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => showTransactionDialog(existing: item),
                          child: const Icon(Icons.edit_note_outlined, size: 18, color: purple),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => deleteTransaction(item),
                          child: const Icon(Icons.delete_outline, size: 18, color: red),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  IconData categoryIcon(String category) {
    switch (category) {
      case 'Makanan':
        return Icons.restaurant_outlined;
      case 'Transportasi':
        return Icons.directions_car_outlined;
      case 'Belanja':
        return Icons.shopping_bag_outlined;
      case 'Tagihan':
        return Icons.receipt_long_outlined;
      case 'Pendidikan':
        return Icons.school_outlined;
      default:
        return Icons.category_outlined;
    }
  }

  Widget calendarView() {
    final firstDay = DateTime(selectedMonth.year, selectedMonth.month, 1).weekday % 7;
    final daysInMonth = DateTime(selectedMonth.year, selectedMonth.month + 1, 0).day;
    final cells = ((firstDay + daysInMonth) / 7).ceil() * 7;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.darkMode ? bgCard : lightCard,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            children: ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab']
                .map(
                  (day) => Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          day,
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          Expanded(
            child: GridView.builder(
              itemCount: cells.round(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: 0.92,
              ),
              itemBuilder: (context, index) {
                final day = index - firstDay + 1;
                if (day < 1 || day > daysInMonth) {
                  return const SizedBox.shrink();
                }

                final hasTransaction = monthTransactions.any((t) => t.date.day == day);
                final isToday = DateTime.now().year == selectedMonth.year &&
                    DateTime.now().month == selectedMonth.month &&
                    DateTime.now().day == day;

                return Container(
                  margin: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: isToday ? green.withValues(alpha: 0.18) : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isToday ? green : const Color(0xFF343449),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$day',
                        style: TextStyle(
                          color: isToday ? green : (widget.darkMode ? Colors.white : Colors.black87),
                        ),
                      ),
                      if (hasTransaction)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          width: 5,
                          height: 5,
                          decoration: const BoxDecoration(
                            color: purple,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget monthlyView() {
    final grouped = <int, double>{};
    for (final item in monthTransactions) {
      grouped[item.date.day] =
          (grouped[item.date.day] ?? 0) + (item.income ? item.amount : -item.amount);
    }

    final entries = grouped.entries.toList()..sort((a, b) => b.key.compareTo(a.key));

    if (entries.isEmpty) {
      return emptyState(
        'Belum ada data',
        'Transaksi akan muncul per tanggal di sini.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Ringkasan per tanggal',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 12),
        ...entries.take(12).map((entry) {
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: widget.darkMode ? bgCard : lightCard,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(child: Text('Tanggal ${entry.key}')),
                Text(
                  rupiah(entry.value),
                  style: TextStyle(
                    color: entry.value >= 0 ? greenDeep : red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget summaryView() {
    final count = monthTransactions.length;
    final avg = count == 0 ? 0.0 : expenseTotal / count;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Ringkasan bulan ini',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 12),
        summaryLine('Jumlah transaksi', '$count'),
        summaryLine('Total pemasukan', rupiah(incomeTotal), valueColor: greenDeep),
        summaryLine('Total pengeluaran', rupiah(expenseTotal), valueColor: red),
        summaryLine('Rata-rata pengeluaran', rupiah(avg), valueColor: purple),
      ],
    );
  }

  Widget summaryLine(String label, String value, {Color valueColor = Colors.white}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: widget.darkMode ? bgCard : lightCard,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: widget.darkMode ? muted : Colors.black54),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget statisticsPage() {
    final total = incomeTotal + expenseTotal;
    final incomePercent = total == 0 ? 0.0 : incomeTotal / total;
    final expensePercent = total == 0 ? 0.0 : expenseTotal / total;

    final categoryTotals = <String, double>{};
    for (final item in monthTransactions) {
      if (!item.income) {
        categoryTotals[item.category] = (categoryTotals[item.category] ?? 0) + item.amount;
      }
    }
    final sortedCategories = categoryTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxCategoryValue = sortedCategories.isEmpty
        ? 1.0
        : sortedCategories.first.value;

    return pageShell(
      title: 'Statistik',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        children: [
          monthSelector(),
          const SizedBox(height: 16),
          balanceCard(),
          const SizedBox(height: 18),
          const Text(
            'Arus keuangan',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 12),
          statisticBar('Pemasukan', incomeTotal, incomePercent, greenDeep),
          const SizedBox(height: 14),
          statisticBar('Pengeluaran', expenseTotal, expensePercent, red),
          const SizedBox(height: 22),
          const Text(
            'Pengeluaran berdasarkan kategori',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 12),
          if (sortedCategories.isEmpty)
            emptyState('Belum ada data', 'Belum ada pengeluaran untuk bulan ini.')
          else
            ...sortedCategories.map((entry) {
              final ratio = entry.value / maxCategoryValue;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: widget.darkMode ? bgCard : lightCard,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(entry.key)),
                        Text(
                          rupiah(entry.value),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: ratio.clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: widget.darkMode ? const Color(0xFF2A3448) : const Color(0xFFEAEFF7),
                        color: purple,
                      ),
                    ),
                  ],
                ),
              );
            }),
          const SizedBox(height: 22),
          const Text(
            'Rincian transaksi',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 10),
          transactionList(monthTransactions),
        ],
      ),
    );
  }

  Widget statisticBar(String label, double amount, double percent, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: widget.darkMode ? bgCard : lightCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(
                rupiah(amount),
                style: TextStyle(color: color, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: percent.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: widget.darkMode ? const Color(0xFF2D3850) : const Color(0xFFE6ECF5),
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget assetsPage() {
    final isDark = widget.darkMode;
    final total = totalAssetValue;

    return pageShell(
      title: 'Aset',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [const Color(0xFF2D365C), const Color(0xFF1E2336)]
                    : [const Color(0xFFEEF7FF), const Color(0xFFE8F7EE)],
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.savings_outlined, color: greenDeep, size: 32),
                const SizedBox(height: 16),
                Text(
                  'Total nilai aset',
                  style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
                ),
                const SizedBox(height: 8),
                Text(
                  rupiah(total),
                  style: const TextStyle(
                    color: greenDeep,
                    fontWeight: FontWeight.bold,
                    fontSize: 28,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Daftar aset',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 12),
          if (assets.isEmpty)
            emptyState('Belum ada aset', 'Tambahkan aset Anda untuk mulai menghitung nilai kekayaan.')
          else
            ...assets.map((asset) {
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: isDark ? bgCard : lightCard,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: purple.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.account_balance_wallet_rounded, color: purple),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            asset.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${asset.type} • ${DateFormat('dd MMM yyyy', 'id_ID').format(asset.date)}',
                            style: const TextStyle(color: muted, fontSize: 11),
                          ),
                          if ((asset.note ?? '').isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              asset.note ?? '',
                              style: const TextStyle(color: muted, fontSize: 11),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          rupiah(asset.value),
                          style: const TextStyle(
                            color: greenDeep,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () => showAssetDialog(existing: asset),
                              child: const Icon(Icons.edit_note_outlined, size: 18, color: purple),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => deleteAsset(asset),
                              child: const Icon(Icons.delete_outline, size: 18, color: red),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget settingsPage() {
    final isDark = widget.darkMode;
    return pageShell(
      title: 'Lainnya',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: isDark ? bgCard : lightCard,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: green.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.person_outline, color: green, size: 28),
                ),
                const SizedBox(width: 14),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pengguna Pockettivity',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'Kelola keuangan pribadi',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Pengaturan',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: isDark ? bgCard : lightCard,
              borderRadius: BorderRadius.circular(15),
              child: SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                title: const Text('Tema gelap'),
                subtitle: const Text('Aktifkan atau nonaktifkan tampilan gelap'),
                value: isDark,
                onChanged: widget.onThemeChanged,
              ),
            ),
          ),
          settingsTile(Icons.category_outlined, 'Kategori transaksi', 'Makanan, transportasi, dan lainnya'),
          settingsTile(Icons.calendar_month_outlined, 'Periode laporan', 'Lihat data berdasarkan bulan'),
          settingsTile(Icons.lock_outline, 'Privasi', 'Data hanya disimpan di perangkat'),
          settingsTile(Icons.info_outline, 'Tentang Pockettivity', 'Aplikasi pencatat keuangan pribadi'),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => showAboutDialog(
              context: context,
              applicationName: 'Pockettivity',
              applicationVersion: '1.0.0',
              applicationLegalese: 'Pencatat keuangan pribadi yang menyimpan data di perangkat Anda.',
            ),
            icon: const Icon(Icons.info_outline),
            label: const Text('Tentang aplikasi'),
          ),
        ],
      ),
    );
  }

  Widget settingsTile(IconData icon, String title, String subtitle) {
    final isDark = widget.darkMode;
    return Material(
      color: isDark ? bgCard : lightCard,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$title belum memiliki pengaturan lanjutan.')),
          );
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
          ),
          child: Row(
            children: [
              Icon(icon, color: purple),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: const TextStyle(color: muted, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget emptyState(String title, String subtitle) {
    final isDark = widget.darkMode;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: isDark ? bgCard : lightCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Icon(Icons.receipt_long_outlined, color: muted, size: 34),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}