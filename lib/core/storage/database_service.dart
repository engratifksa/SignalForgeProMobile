import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseService {
  static Database? _database;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('signal_forge.db');
    return _database!;
  }

  static Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
    );
  }

  static Future<void> _createDB(Database db, int version) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const numType = 'REAL NOT NULL';
    const intType = 'INTEGER NOT NULL';

    // Signals Table
    await db.execute('''
      CREATE TABLE signals (
        id $idType,
        asset $textType,
        direction $textType,
        entryPrice $numType,
        tp1 $numType,
        tp2 $numType,
        tp3 $numType,
        tp4 $numType,
        stopLoss $numType,
        timestamp $intType,
        status $textType
      )
    ''');

    // Trade Logs Table
    await db.execute('''
      CREATE TABLE trade_logs (
        id $idType,
        signalId $intType,
        binanceOrderId $textType,
        asset $textType,
        executedPrice $numType,
        quantity $numType,
        timestamp $intType,
        status $textType,
        FOREIGN KEY (signalId) REFERENCES signals (id)
      )
    ''');
  }

  // --- Helpers for Signals ---
  
  static Future<int> insertSignal(Map<String, dynamic> signal) async {
    final db = await DatabaseService.database;
    return await db.insert('signals', signal);
  }

  static Future<List<Map<String, dynamic>>> getSignals() async {
    final db = await DatabaseService.database;
    return await db.query('signals', orderBy: 'timestamp DESC');
  }

  static Future<void> deleteAllSignals() async {
    final db = await DatabaseService.database;
    await db.delete('signals');
  }

  static Future<Map<String, dynamic>?> getSignalById(int id) async {
    final db = await DatabaseService.database;
    final results = await db.query('signals', where: 'id = ?', whereArgs: [id]);
    if (results.isNotEmpty) {
      return results.first;
    }
    return null;
  }

  // --- Helpers for Trades ---

  static Future<void> updateSignalStatus(int id, String status) async {
    final db = await DatabaseService.database;
    await db.update('signals', {'status': status}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<int> insertTrade(Map<String, dynamic> trade) async {
    final db = await DatabaseService.database;
    return await db.insert('trade_logs', trade);
  }

  static Future<List<Map<String, dynamic>>> getTrades() async {
    final db = await DatabaseService.database;
    return await db.query('trade_logs', orderBy: 'timestamp DESC');
  }

  static Future<void> updateTradeStatus(int id, String status) async {
    final db = await DatabaseService.database;
    await db.update('trade_logs', {'status': status}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deleteAllTrades() async {
    final db = await DatabaseService.database;
    await db.delete('trade_logs');
  }

  // Singleton pattern
  DatabaseService._init();
  static final DatabaseService instance = DatabaseService._init();
}
