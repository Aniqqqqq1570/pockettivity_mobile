import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pockettivity_experience.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  runApp(const PockettivityApp());
}

const Color greenDeep = Color(0xFF176B52);
const Color greenLight = Color(0xFFE5F4EC);
const Color backgroundColor = Color(0xFFF7F8F6);
const Color textColor = Color(0xFF24332D);

class PockettivityApp extends StatelessWidget {
  const PockettivityApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Pockettivity',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B0B18),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00D632),
          brightness: Brightness.dark,
          surface: const Color(0xFF19192F),
        ),
      ),
      home: const PockettivityExperience(),
    );
  }
}

class TransactionItem {
  final String title;
  final double amount;
  final String type;
  final DateTime date;

  TransactionItem({
    required this.title,
    required this.amount,
    required this.type,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
    'title': title,
    'amount': amount,
    'type': type,
    'date': date.toIso8601String(),
  };

  factory TransactionItem.fromJson(Map<String, dynamic> json) {
    return TransactionItem(
      title: json['title'] ?? '',
      amount: (json['amount'] as num).toDouble(),
      type: json['type'] ?? 'Pengeluaran',
      date: DateTime.parse(json['date']),
    );
  }
}

class AssetItem {
  final String name;
  final double value;

  AssetItem({required this.name, required this.value});

  Map<String, dynamic> toJson() => {'name': name, 'value': value};

  factory AssetItem.fromJson(Map<String, dynamic> json) {
    return AssetItem(
      name: json['name'] ?? '',
      value: (json['value'] as num).toDouble(),
    );
  }
}

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int selectedPage = 0;
  bool isLoaded = false;

  final List<TransactionItem> transactions = [];
  final List<AssetItem> assets = [];

  SharedPreferences? prefs;

  final currencyFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  String money(double value) => currencyFormat.format(value);

  double get totalIncome => transactions
      .where((item) => item.type == 'Pemasukan')
      .fold(0.0, (sum, item) => sum + item.amount);

  double get totalExpense => transactions
      .where((item) => item.type == 'Pengeluaran')
      .fold(0.0, (sum, item) => sum + item.amount);

  double get totalAssets => assets.fold(0.0, (sum, item) => sum + item.value);

  @override
  void initState() {
    super.initState();
    loadData();
  }

  Future<void> loadData() async {
    try {
      prefs = await SharedPreferences.getInstance();

      final transactionData = prefs!.getString('transactions');
      final assetData = prefs!.getString('assets');

      if (transactionData != null) {
        final List decoded = jsonDecode(transactionData);
        transactions.addAll(
          decoded.map(
            (item) => TransactionItem.fromJson(Map<String, dynamic>.from(item)),
          ),
        );
      }

      if (assetData != null) {
        final List decoded = jsonDecode(assetData);
        assets.addAll(
          decoded.map(
            (item) => AssetItem.fromJson(Map<String, dynamic>.from(item)),
          ),
        );
      }
    } catch (e) {
      debugPrint('Gagal memuat data: $e');
    }

    if (mounted) {
      setState(() => isLoaded = true);
    }
  }

  Future<void> saveData() async {
    prefs ??= await SharedPreferences.getInstance();

    await prefs!.setString(
      'transactions',
      jsonEncode(transactions.map((item) => item.toJson()).toList()),
    );

    await prefs!.setString(
      'assets',
      jsonEncode(assets.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> addTransaction() async {
    final titleController = TextEditingController();
    final amountController = TextEditingController();
    String type = 'Pengeluaran';

    final result = await showDialog<TransactionItem>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Tambah Transaksi'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Nama transaksi',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Nominal',
                        prefixText: 'Rp ',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: type,
                      decoration: const InputDecoration(
                        labelText: 'Jenis transaksi',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Pemasukan',
                          child: Text('Pemasukan'),
                        ),
                        DropdownMenuItem(
                          value: 'Pengeluaran',
                          child: Text('Pengeluaran'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => type = value);
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () {
                    final title = titleController.text.trim();
                    final amount = double.tryParse(
                      amountController.text.replaceAll('.', ''),
                    );

                    if (title.isEmpty || amount == null || amount <= 0) {
                      return;
                    }

                    Navigator.pop(
                      dialogContext,
                      TransactionItem(
                        title: title,
                        amount: amount,
                        type: type,
                        date: DateTime.now(),
                      ),
                    );
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );

    titleController.dispose();
    amountController.dispose();

    if (result != null) {
      setState(() => transactions.insert(0, result));
      await saveData();
    }
  }

  Future<void> addAsset() async {
    final nameController = TextEditingController();
    final valueController = TextEditingController();

    final result = await showDialog<AssetItem>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tambah Aset'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Nama aset',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: valueController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Nilai aset',
                  prefixText: 'Rp ',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final name = nameController.text.trim();
              final value = double.tryParse(
                valueController.text.replaceAll('.', ''),
              );

              if (name.isEmpty || value == null || value <= 0) return;

              Navigator.pop(dialogContext, AssetItem(name: name, value: value));
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    nameController.dispose();
    valueController.dispose();

    if (result != null) {
      setState(() => assets.add(result));
      await saveData();
    }
  }

  Future<void> deleteAllData() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus semua data?'),
        content: const Text('Seluruh transaksi dan aset akan dihapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() {
        transactions.clear();
        assets.clear();
      });
      await saveData();
    }
  }

  Widget pageTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 27,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
        const SizedBox(height: 5),
        Text(subtitle, style: const TextStyle(color: Colors.grey)),
      ],
    );
  }

  Widget summaryCard(String title, double amount, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: greenLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: greenDeep),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Colors.grey)),
                const SizedBox(height: 5),
                Text(
                  money(amount),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget quickCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          CircleAvatar(
            backgroundColor: color,
            child: Icon(icon, color: greenDeep),
          ),
          Text(title, style: const TextStyle(color: Colors.grey)),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget sectionTitle(String title, {Widget? trailing}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
        ?trailing,
      ],
    );
  }

  Widget balanceDetail(String title, double amount) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 5),
          Text(
            money(amount),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget homePage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
      children: [
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: greenDeep,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.account_balance_wallet_outlined,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pockettivity',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                  ),
                  Text(
                    'Catatan keuangan pribadimu',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => setState(() => selectedPage = 3),
              icon: const Icon(Icons.person_outline),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          DateFormat('EEEE, d MMMM y', 'id_ID').format(DateTime.now()),
          style: const TextStyle(color: Colors.grey),
        ),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF176B52), Color(0xFF24866A)],
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Saldo saat ini',
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 10),
              Text(
                money(totalIncome - totalExpense),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 29,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 24),
              const Divider(color: Colors.white24),
              const SizedBox(height: 12),
              Row(
                children: [
                  balanceDetail('Pemasukan', totalIncome),
                  const SizedBox(width: 16),
                  balanceDetail('Pengeluaran', totalExpense),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.45,
          children: [
            quickCard(
              'Pemasukan',
              money(totalIncome),
              Icons.trending_up,
              greenLight,
            ),
            quickCard(
              'Pengeluaran',
              money(totalExpense),
              Icons.trending_down,
              const Color(0xFFFFEAE7),
            ),
            quickCard(
              'Total Aset',
              money(totalAssets),
              Icons.savings_outlined,
              const Color(0xFFE8EEFF),
            ),
            quickCard(
              'Transaksi',
              '${transactions.length} data',
              Icons.receipt_long_outlined,
              const Color(0xFFFFF2D9),
            ),
          ],
        ),
        const SizedBox(height: 26),
        sectionTitle(
          'Transaksi Terbaru',
          trailing: TextButton(
            onPressed: () => setState(() => selectedPage = 1),
            child: const Text('Lihat semua'),
          ),
        ),
        const SizedBox(height: 8),
        if (transactions.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(Icons.receipt_long_outlined, size: 40, color: Colors.grey),
                SizedBox(height: 10),
                Text(
                  'Belum ada transaksi',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 5),
                Text(
                  'Tekan tombol + untuk mencatat transaksi pertamamu.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              ],
            ),
          )
        else
          ...transactions.take(5).map(transactionTile),
      ],
    );
  }

  Widget transactionTile(TransactionItem item) {
    final isIncome = item.type == 'Pemasukan';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: isIncome ? greenLight : const Color(0xFFFFEAE7),
            child: Icon(
              isIncome ? Icons.south_west : Icons.north_east,
              color: isIncome ? greenDeep : Colors.redAccent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.type} • ${DateFormat('d MMM y', 'id_ID').format(item.date)}',
                  style: const TextStyle(color: Colors.grey, fontSize: 11),
                ),
              ],
            ),
          ),
          Text(
            '${isIncome ? '+' : '-'}${money(item.amount)}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isIncome ? greenDeep : Colors.redAccent,
            ),
          ),
        ],
      ),
    );
  }

  Widget statisticsPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 100),
      children: [
        pageTitle('Statistik', 'Ringkasan kondisi keuanganmu'),
        const SizedBox(height: 24),
        summaryCard('Total Pemasukan', totalIncome, Icons.trending_up),
        const SizedBox(height: 12),
        summaryCard('Total Pengeluaran', totalExpense, Icons.trending_down),
        const SizedBox(height: 12),
        summaryCard(
          'Selisih Saldo',
          totalIncome - totalExpense,
          Icons.account_balance_wallet_outlined,
        ),
        const SizedBox(height: 26),
        sectionTitle('Semua Transaksi'),
        const SizedBox(height: 12),
        if (transactions.isEmpty)
          const Text(
            'Belum ada data transaksi.',
            style: TextStyle(color: Colors.grey),
          )
        else
          ...transactions.map(transactionTile),
      ],
    );
  }

  Widget assetsPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 100),
      children: [
        pageTitle('Aset Saya', 'Kelola nilai aset yang kamu miliki'),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: greenDeep,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.savings_outlined, color: Colors.white, size: 30),
              const SizedBox(height: 15),
              const Text(
                'Total Nilai Aset',
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 8),
              Text(
                money(totalAssets),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        sectionTitle(
          'Daftar Aset',
          trailing: TextButton.icon(
            onPressed: addAsset,
            icon: const Icon(Icons.add),
            label: const Text('Tambah'),
          ),
        ),
        const SizedBox(height: 12),
        if (assets.isEmpty)
          const Text(
            'Belum ada aset. Tekan Tambah untuk mencatat asetmu.',
            style: TextStyle(color: Colors.grey),
          )
        else
          ...assets.asMap().entries.map((entry) {
            final index = entry.key;
            final asset = entry.value;

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: greenLight,
                    child: Icon(Icons.savings_outlined, color: greenDeep),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          asset.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          money(asset.value),
                          style: const TextStyle(color: greenDeep),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () async {
                      setState(() => assets.removeAt(index));
                      await saveData();
                    },
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.redAccent,
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget settingsPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 100),
      children: [
        pageTitle('Pengaturan', 'Kelola aplikasi dan data keuanganmu'),
        const SizedBox(height: 28),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Column(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: greenLight,
                child: Icon(Icons.person_outline, size: 38, color: greenDeep),
              ),
              SizedBox(height: 12),
              Text(
                'Pengguna Pockettivity',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'Pengelola keuangan pribadi',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Umum',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(
                  Icons.delete_outline,
                  color: Colors.redAccent,
                ),
                title: const Text('Hapus Semua Data'),
                subtitle: const Text('Hapus seluruh transaksi dan aset'),
                trailing: const Icon(Icons.chevron_right),
                onTap: deleteAllData,
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              const ListTile(
                leading: Icon(Icons.info_outline, color: greenDeep),
                title: Text('Tentang Pockettivity'),
                subtitle: Text('Aplikasi pencatatan keuangan pribadi'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Center(
          child: Text(
            'Pockettivity v1.0.0',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!isLoaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: greenDeep)),
      );
    }

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: selectedPage == 0
            ? homePage()
            : selectedPage == 1
            ? statisticsPage()
            : selectedPage == 2
            ? assetsPage()
            : settingsPage(),
      ),
      floatingActionButton: selectedPage == 0 || selectedPage == 2
          ? FloatingActionButton(
              backgroundColor: greenDeep,
              foregroundColor: Colors.white,
              onPressed: selectedPage == 0 ? addTransaction : addAsset,
              child: const Icon(Icons.add),
            )
          : null,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          height: 70,
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 15,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: Row(
            children: [
              navItem(Icons.home_outlined, 'Beranda', 0),
              navItem(Icons.bar_chart_outlined, 'Statistik', 1),
              navItem(Icons.savings_outlined, 'Aset', 2),
              navItem(Icons.settings_outlined, 'Pengaturan', 3),
            ],
          ),
        ),
      ),
    );
  }

  Widget navItem(IconData icon, String label, int index) {
    final selected = selectedPage == index;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => selectedPage = index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: selected ? greenDeep : Colors.grey, size: 23),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                color: selected ? greenDeep : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
