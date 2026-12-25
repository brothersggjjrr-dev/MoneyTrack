import 'dart:io';
import 'package:excel/excel.dart' hide Border;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'db.dart';

const hijau = Color(0xFF047857);
late SharedPreferences prefs;
final gelap = ValueNotifier(false);
String rp(num n) => NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0).format(n);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  gelap.value = prefs.getBool('gelap') ?? false;
  runApp(ValueListenableBuilder(
    valueListenable: gelap,
    builder: (_, g, __) => MaterialApp(
      title: 'MoneyTrack',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: hijau),
      darkTheme: ThemeData(colorSchemeSeed: hijau, brightness: Brightness.dark),
      themeMode: g ? ThemeMode.dark : ThemeMode.light,
      home: prefs.getString('pin') == null ? const Home() : const Kunci(),
    ),
  ));
}

Future<String?> tanya(BuildContext c, String judul, {bool rahasia = false}) {
  var isi = '';
  return showDialog<String>(
    context: c,
    builder: (c) => AlertDialog(
      title: Text(judul),
      content: TextField(
        autofocus: true,
        obscureText: rahasia,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (v) => isi = v,
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(c, isi), child: const Text('OK'))],
    ),
  );
}

class Kunci extends StatelessWidget {
  const Kunci({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: FilledButton.icon(
            icon: const Icon(Icons.lock),
            label: const Text('Masukkan PIN'),
            onPressed: () async {
              final p = await tanya(context, 'PIN', rahasia: true);
              if (p == prefs.getString('pin') && context.mounted) {
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const Home()));
              }
            },
          ),
        ),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<Map<String, dynamic>> data = [];
  int tab = 0;
  String cari = '';
  DateTime bulan = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    muat();
  }

  Future<void> muat() async {
    final d = await Db.all();
    setState(() => data = d);
  }

  int total(Iterable<Map> l, int masuk) =>
      l.where((t) => t['masuk'] == masuk).fold(0, (a, t) => a + (t['jumlah'] as int));

  List<Map<String, dynamic>> get bulanIni => data
      .where((t) => (t['tanggal'] as String).startsWith(DateFormat('yyyy-MM').format(bulan)))
      .toList();

  Future<void> form([Map<String, dynamic>? t]) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => FormTrx(t)));
    muat();
  }

  Future<void> ekspor() async {
    final x = Excel.createExcel();
    final s = x['Transaksi'];
    s.appendRow(['Tanggal', 'Jenis', 'Kategori', 'Jumlah', 'Catatan'].map((e) => TextCellValue(e)).toList());
    for (final t in data) {
      s.appendRow([
        TextCellValue(t['tanggal']),
        TextCellValue(t['masuk'] == 1 ? 'Pemasukan' : 'Pengeluaran'),
        TextCellValue(t['kategori']),
        IntCellValue(t['jumlah']),
        TextCellValue(t['catatan'] ?? ''),
      ]);
    }
    final r = x['Ringkasan'];
    final m = total(data, 1), k = total(data, 0);
    for (final e in {'Pemasukan': m, 'Pengeluaran': k, 'Saldo': m - k}.entries) {
      r.appendRow([TextCellValue(e.key), IntCellValue(e.value)]);
    }
    x.delete('Sheet1');
    final f = File('${(await getTemporaryDirectory()).path}/moneytrack.xlsx');
    await f.writeAsBytes(x.save()!);
    await Share.shareXFiles([XFile(f.path)]);
  }

  Widget item(Map<String, dynamic> t) => Dismissible(
        key: ValueKey(t['id']),
        background: Container(color: Colors.red),
        confirmDismiss: (_) => showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Hapus transaksi?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
              TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Hapus')),
            ],
          ),
        ),
        onDismissed: (_) async {
          setState(() => data = data.where((e) => e['id'] != t['id']).toList());
          await Db.delete(t['id']);
        },
        child: ListTile(
          onTap: () => form(t),
          title: Text(t['kategori']),
          subtitle: Text('${t['tanggal']}  ${t['catatan'] ?? ''}'),
          trailing: Text('${t['masuk'] == 1 ? '+' : '-'} ${rp(t['jumlah'])}',
              style: TextStyle(color: t['masuk'] == 1 ? Colors.green : Colors.red)),
        ),
      );

  Widget beranda() {
    final saldo = total(data, 1) - total(data, 0);
    final target = prefs.getInt('target') ?? 0;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: hijau, borderRadius: BorderRadius.circular(20)),
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white, fontSize: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Total Saldo'),
            Text(rp(saldo), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
            Text('Masuk bulan ini: ${rp(total(bulanIni, 1))}'),
            Text('Keluar bulan ini: ${rp(total(bulanIni, 0))}'),
          ]),
        ),
      ),
      ListTile(
        title: Text('Target tabungan: ${rp(target)}'),
        subtitle: LinearProgressIndicator(value: target > 0 ? (saldo / target).clamp(0.0, 1.0) : 0),
        trailing: const Icon(Icons.edit),
        onTap: () async {
          final v = await tanya(context, 'Target (Rp)');
          if (v != null) await prefs.setInt('target', int.tryParse(v) ?? 0);
          setState(() {});
        },
      ),
      ...data.take(5).map(item),
    ]);
  }

  Widget navBulan() => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () => setState(() => bulan = DateTime(bulan.year, bulan.month - 1))),
        Text(DateFormat('MM / yyyy').format(bulan)),
        IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () => setState(() => bulan = DateTime(bulan.year, bulan.month + 1))),
      ]);

  Widget riwayat() {
    final l = bulanIni
        .where((t) => '${t['kategori']} ${t['catatan']}'.toLowerCase().contains(cari.toLowerCase()))
        .toList();
    return Column(children: [
      navBulan(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextFormField(
          initialValue: cari,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cari'),
          onChanged: (v) => setState(() => cari = v),
        ),
      ),
      Expanded(child: ListView(children: l.map(item).toList())),
    ]);
  }

  Widget grafik() {
    final per = <String, int>{};
    for (final t in bulanIni.where((t) => t['masuk'] == 0)) {
      per[t['kategori']] = (per[t['kategori']] ?? 0) + (t['jumlah'] as int);
    }
    final e = per.entries.toList();
    Color warna(int i) => Colors.primaries[i % Colors.primaries.length];
    return ListView(children: [
      navBulan(),
      if (e.isEmpty)
        const Center(child: Text('Belum ada pengeluaran'))
      else
        SizedBox(
          height: 260,
          child: PieChart(PieChartData(sections: [
            for (var i = 0; i < e.length; i++)
              PieChartSectionData(value: e[i].value.toDouble(), color: warna(i), title: '', radius: 80),
          ])),
        ),
      for (var i = 0; i < e.length; i++)
        ListTile(leading: CircleAvatar(backgroundColor: warna(i), radius: 8), title: Text(e[i].key), trailing: Text(rp(e[i].value))),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('MoneyTrack'), actions: [
          IconButton(icon: const Icon(Icons.file_download), tooltip: 'Ekspor Excel', onPressed: ekspor),
          IconButton(
              icon: const Icon(Icons.dark_mode),
              onPressed: () {
                gelap.value = !gelap.value;
                prefs.setBool('gelap', gelap.value);
              }),
          IconButton(
              icon: const Icon(Icons.pin),
              tooltip: 'Atur PIN (kosong = mati)',
              onPressed: () async {
                final p = await tanya(context, 'PIN baru (kosongkan untuk mematikan)', rahasia: true);
                if (p == null) return;
                p.isEmpty ? await prefs.remove('pin') : await prefs.setString('pin', p);
              }),
        ]),
        body: [beranda, riwayat, grafik][tab](),
        floatingActionButton: FloatingActionButton(onPressed: () => form(), child: const Icon(Icons.add)),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home), label: 'Beranda'),
            NavigationDestination(icon: Icon(Icons.history), label: 'Riwayat'),
            NavigationDestination(icon: Icon(Icons.pie_chart), label: 'Grafik'),
          ],
        ),
      );
}

class FormTrx extends StatefulWidget {
  final Map<String, dynamic>? t;
  const FormTrx(this.t, {super.key});
  @override
  State<FormTrx> createState() => _FormState();
}

class _FormState extends State<FormTrx> {
  late int masuk = widget.t?['masuk'] ?? 0;
  late final jumlah = TextEditingController(text: '${widget.t?['jumlah'] ?? ''}');
  late final catatan = TextEditingController(text: widget.t?['catatan'] ?? '');
  late DateTime tgl = DateTime.tryParse(widget.t?['tanggal'] ?? '') ?? DateTime.now();
  late List<String> kategori = prefs.getStringList('kategori') ??
      ['Makan', 'Transport', 'Belanja', 'Tagihan', 'Gaji', 'Lainnya'];
  late String pilih = widget.t?['kategori'] ?? kategori.first;

  Future<void> kategoriBaru() async {
    var nama = '';
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Kategori baru'),
        content: TextField(onChanged: (v) => nama = v.trim()),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
    if (nama.isEmpty) return;
    setState(() {
      if (!kategori.contains(nama)) kategori = [...kategori, nama];
      pilih = nama;
    });
    await prefs.setStringList('kategori', kategori);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.t == null ? 'Tambah' : 'Ubah')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Pengeluaran')),
              ButtonSegment(value: 1, label: Text('Pemasukan')),
            ],
            selected: {masuk},
            onSelectionChanged: (s) => setState(() => masuk = s.first),
          ),
          TextField(
            controller: jumlah,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Jumlah (Rp)'),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final k in {...kategori, pilih})
              ChoiceChip(label: Text(k), selected: k == pilih, onSelected: (_) => setState(() => pilih = k)),
            ActionChip(label: const Text('+ Baru'), onPressed: kategoriBaru),
          ]),
          TextField(controller: catatan, decoration: const InputDecoration(labelText: 'Catatan')),
          ListTile(
            title: Text(DateFormat('dd-MM-yyyy').format(tgl)),
            trailing: const Icon(Icons.calendar_today),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: tgl, firstDate: DateTime(2000), lastDate: DateTime(2100));
              if (d != null) setState(() => tgl = d);
            },
          ),
          FilledButton(
            child: const Text('Simpan'),
            onPressed: () async {
              final n = int.tryParse(jumlah.text) ?? 0;
              if (n <= 0) return;
              await Db.save({
                'masuk': masuk,
                'jumlah': n,
                'kategori': pilih,
                'catatan': catatan.text,
                'tanggal': DateFormat('yyyy-MM-dd').format(tgl),
              }, widget.t?['id']);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ]),
      );
}
