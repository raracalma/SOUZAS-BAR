import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Filtra e ordena datas como instantes locais, inclusive ISO com UTC/offset.
/// Datas inválidas falham explicitamente, sem apagar ou ocultar registros.
List<Map<String, Object?>> selectHistoryRows(
  Iterable<Map<String, Object?>> rows, {
  DateTime? startInclusive,
  DateTime? endExclusive,
}) {
  final entries = rows.map((row) => (
    row: row,
    date: DateTime.parse(row['created_at'] as String).toLocal(),
  )).where((entry) =>
      (startInclusive == null || !entry.date.isBefore(startInclusive)) &&
      (endExclusive == null || entry.date.isBefore(endExclusive))).toList();
  entries.sort((a, b) {
    final byDate = b.date.compareTo(a.date);
    return byDate != 0 ? byDate : (b.row['id'] as int).compareTo(a.row['id'] as int);
  });
  return entries.map((entry) => entry.row).toList(growable: false);
}

class BarDatabase {
  BarDatabase._();
  static final BarDatabase instance = BarDatabase._();
  Database? _db;
  Future<Database>? _opening;

  Future<Database> get database {
    final current = _db;
    if (current != null) return Future.value(current);
    return _opening ??= _openDatabase();
  }

  Future<Database> _openDatabase() async {
    try {
      final root = await getDatabasesPath();
      _db = await openDatabase(
      p.join(root, 'souzas_bar.db'),
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE orders (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            customer TEXT NOT NULL DEFAULT '',
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            is_closed INTEGER NOT NULL DEFAULT 0,
            payment_method TEXT NOT NULL DEFAULT '',
            amount_received REAL NOT NULL DEFAULT 0,
            is_deleted INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE order_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            order_id INTEGER NOT NULL,
            name TEXT NOT NULL DEFAULT '',
            quantity REAL NOT NULL DEFAULT 1,
            price REAL NOT NULL DEFAULT 0,
            FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE
          )
        ''');
        await db.execute('''
          CREATE TABLE settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
        await db.execute('CREATE INDEX idx_orders_date ON orders(created_at)');
        await db.execute('CREATE INDEX idx_items_order ON order_items(order_id)');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            "ALTER TABLE orders ADD COLUMN payment_method TEXT NOT NULL DEFAULT ''"
          );
          await db.execute(
            'ALTER TABLE orders ADD COLUMN amount_received REAL NOT NULL DEFAULT 0'
          );
        }
        if (oldVersion < 3) {
          await db.execute(
            'ALTER TABLE orders ADD COLUMN is_deleted INTEGER NOT NULL DEFAULT 0'
          );
        }
      },
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      );
      return _db!;
    } catch (_) {
      // Uma falha de abertura não impede uma tentativa posterior.
      _opening = null;
      rethrow;
    }
  }

  Future<int> createOrder(Map<String, Object?> order,
      List<Map<String, Object?>> items) async {
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('orders', order);
      for (final item in items) {
        await txn.insert('order_items', {...item, 'order_id': id});
      }
      return id;
    });
  }

  Future<void> updateOrder(int id, Map<String, Object?> order,
      List<Map<String, Object?>> items) async {
    final db = await database;
    await db.transaction((txn) async {
      final changed = await txn.update(
        'orders', order,
        where: 'id = ? AND is_deleted = 0', whereArgs: [id],
      );
      if (changed == 0) {
        throw StateError('Comanda $id não encontrada no banco de dados.');
      }
      await txn.delete('order_items', where: 'order_id = ?', whereArgs: [id]);
      for (final item in items) {
        await txn.insert('order_items', {...item, 'order_id': id});
      }
    });
  }

  Future<List<Map<String, Object?>>> loadOrders() async {
    final db = await database;
    final orders = await db.query('orders',
        where: 'is_deleted = 0', orderBy: 'created_at DESC');
    return _attachItems(db, orders);
  }

  Future<List<Map<String, Object?>>> loadCompletedOrders({
    DateTime? startInclusive,
    DateTime? endExclusive,
  }) async {
    final db = await database;
    // Só metadados inicialmente: datas com e sem fuso não são comparáveis
    // como texto. Os itens são carregados apenas após o filtro.
    final rows = await db.query('orders',
        where: 'is_deleted = 0 AND is_closed = 1');
    final orders = selectHistoryRows(rows,
        startInclusive: startInclusive, endExclusive: endExclusive);
    return _attachItems(db, orders);
  }

  Future<List<Map<String, Object?>>> _attachItems(
      DatabaseExecutor db, List<Map<String, Object?>> orders) async {
    if (orders.isEmpty) return const [];

    final itemsByOrder = <int, List<Map<String, Object?>>>{};
    const chunkSize = 900;
    for (var offset = 0; offset < orders.length; offset += chunkSize) {
      final chunk = orders.skip(offset).take(chunkSize).toList();
      final ids = chunk.map((order) => order['id'] as int).toList();
      final placeholders = List.filled(ids.length, '?').join(',');
      final items = await db.query(
        'order_items',
        where: 'order_id IN ($placeholders)',
        whereArgs: ids,
        orderBy: 'id ASC',
      );
      for (final item in items) {
        final orderId = item['order_id'] as int;
        (itemsByOrder[orderId] ??= <Map<String, Object?>>[]).add(item);
      }
    }

    return orders.map((order) => <String, Object?>{
      ...order,
      'items': itemsByOrder[order['id'] as int] ?? const <Map<String, Object?>>[],
    }).toList(growable: false);
  }

  Future<void> deleteOrder(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        'orders', {'is_deleted': 1},
        where: 'id = ? AND is_deleted = 0', whereArgs: [id],
      );
    });
  }

  Future<void> saveSetting(String key, String value) async {
    final db = await database;
    await db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> readSetting(String key) async {
    final db = await database;
    final rows = await db.query('settings',
        columns: ['value'], where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }
}
