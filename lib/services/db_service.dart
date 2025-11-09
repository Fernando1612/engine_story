import 'dart:async';

import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/story_model.dart';

class DBService {
  static final DBService _instance = DBService._internal();
  factory DBService() => _instance;
  DBService._internal();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDB();
    return _db!;
  }

  Future<Database> _initDB() async {
    final documentsDirectory = await getApplicationDocumentsDirectory();
    final path = join(documentsDirectory.path, 'engine_story.db');
    return await openDatabase(
      path,
      version: 2,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: _onOpen,
    );
  }

  FutureOr<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE stories (
        id TEXT PRIMARY KEY,
        title TEXT,
        data TEXT,
        createdAt INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE reading_progress (
        storyId TEXT PRIMARY KEY,
        lastPageIndex INTEGER NOT NULL DEFAULT 0,
        lastOpenedAt INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  FutureOr<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS reading_progress (
          storyId TEXT PRIMARY KEY,
          lastPageIndex INTEGER NOT NULL DEFAULT 0,
          lastOpenedAt INTEGER NOT NULL DEFAULT 0
        )
      ''');
    }
  }

  FutureOr<void> _onOpen(Database db) async {
    // Ensure progress table exists (idempotent)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS reading_progress (
        storyId TEXT PRIMARY KEY,
        lastPageIndex INTEGER NOT NULL DEFAULT 0,
        lastOpenedAt INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  Future<List<Story>> getAllStories() async {
    final db = await database;
    final rows = await db.query('stories', orderBy: 'createdAt DESC');
    return rows.map((r) => Story.fromJson(r['data'] as String)).toList();
  }

  Future<void> insertStory(Story story) async {
    final db = await database;
    await db.insert('stories', {
      'id': story.id,
      'title': story.title,
      'data': story.toJson(),
      'createdAt': story.createdAt.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> updateStory(Story story) async {
    final db = await database;
    await db.update(
      'stories',
      {
        'title': story.title,
        'data': story.toJson(),
        'createdAt': story.createdAt.millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [story.id],
    );
  }

  Future<void> deleteStory(String id) async {
    final db = await database;
    await db.delete('stories', where: 'id = ?', whereArgs: [id]);
    await db.delete('reading_progress', where: 'storyId = ?', whereArgs: [id]);
  }

  // Export story as JSON string (full content)
  Future<String?> exportStoryJson(String id) async {
    final db = await database;
    final rows = await db.query('stories', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return rows.first['data'] as String;
  }

  // Import story from JSON (replace if same id)
  Future<void> importStoryJson(String jsonStr) async {
    final story = Story.fromJson(jsonStr);
    await insertStory(story);
  }

  // Reading progress APIs
  Future<int> getLastPageIndex(String storyId) async {
    final db = await database;
    final rows = await db.query('reading_progress', where: 'storyId = ?', whereArgs: [storyId], limit: 1);
    if (rows.isEmpty) return 0;
    final v = rows.first['lastPageIndex'];
    if (v is int) return v;
    if (v is num) return v.toInt();
    return 0;
  }

  Future<void> setLastPageIndex(String storyId, int index) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert(
      'reading_progress',
      {
        'storyId': storyId,
        'lastPageIndex': index,
        'lastOpenedAt': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // Importante: obtener una historia por id
  Future<Story?> getStoryById(String id) async {
    final db = await database;
    final rows = await db.query('stories', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    try {
      return Story.fromJson(rows.first['data'] as String);
    } catch (_) {
      return null;
    }
  }
}
