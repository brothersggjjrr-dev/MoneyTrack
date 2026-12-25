import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class Db {
  static Database? _db;
  static Future<Database> get db async => _db ??= await openDatabase(
        join(await getDatabasesPath(), 'moneytrack.db'),
        version: 1,
        onCreate: (d, v) => d.execute('CREATE TABLE trx(id INTEGER PRIMARY KEY AUTOINCREMENT,'
            'masuk INTEGER, jumlah INTEGER, kategori TEXT, catatan TEXT, tanggal TEXT)'),
      );
  static Future<List<Map<String, dynamic>>> all() async =>
      (await db).query('trx', orderBy: 'tanggal DESC, id DESC');
  static Future<void> save(Map<String, dynamic> t, [int? id]) async {
    final d = await db;
    id == null ? await d.insert('trx', t) : await d.update('trx', t, where: 'id=?', whereArgs: [id]);
  }
  static Future<void> delete(int id) async =>
      (await db).delete('trx', where: 'id=?', whereArgs: [id]);
}
