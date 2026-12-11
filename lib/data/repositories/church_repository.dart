import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;

import '../../core/db/app_database.dart';
import '../church/liturgy.dart';

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Liturgia do dia (API + cache Drift) e anotações da área Igreja.
class ChurchRepository {
  ChurchRepository(this._db, {http.Client? client, this.baseUrl = 'https://liturgia.up.railway.app/v2/'})
      : _client = client ?? http.Client();
  final AppDatabase _db;
  final http.Client _client;
  final String baseUrl;

  DateTime _utc() => DateTime.now().toUtc();

  /// Liturgia do dia: cache primeiro; senão rede (e grava). `null` se offline e sem cache.
  Future<Liturgy?> liturgy(DateTime day) async {
    final key = dayKey(day);
    final cached = await (_db.select(_db.liturgyCache)..where((c) => c.day.equals(key))).getSingleOrNull();
    if (cached != null) {
      final parsed = Liturgy.parse(cached.json);
      if (parsed != null) return parsed;
    }
    return _fetch(day);
  }

  Future<Liturgy?> _fetch(DateTime day) async {
    try {
      final uri = Uri.parse('$baseUrl?dia=${day.day}&mes=${day.month}&ano=${day.year}');
      final res = await _client.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final body = utf8.decode(res.bodyBytes);
      final parsed = Liturgy.parse(body);
      if (parsed == null) return null;
      await _db.into(_db.liturgyCache).insertOnConflictUpdate(
          LiturgyCacheCompanion.insert(day: dayKey(day), json: body, fetchedAt: _utc()));
      return parsed;
    } catch (_) {
      return null;
    }
  }

  /// Baixa hoje + os próximos [days] dias que ainda não estão no cache.
  Future<void> prefetch(DateTime from, {int days = 14}) async {
    for (var i = 0; i <= days; i++) {
      final d = DateTime(from.year, from.month, from.day + i);
      final has = await (_db.select(_db.liturgyCache)..where((c) => c.day.equals(dayKey(d)))).getSingleOrNull();
      if (has == null && await _fetch(d) == null) break; // sem rede: para cedo
    }
  }

  // --- anotações (intenções, diário, paróquia, confissão) ---

  Stream<List<ChurchNote>> watchNotes(String kind) => (_db.select(_db.churchNotes)
        ..where((n) => n.kind.equals(kind) & n.deletedAt.isNull())
        ..orderBy([(n) => OrderingTerm.desc(n.day), (n) => OrderingTerm.desc(n.updatedAt)]))
      .watch();

  Future<void> addNote(String kind, String content, DateTime day) async {
    final c = content.trim();
    if (c.isEmpty) return;
    await _db.into(_db.churchNotes).insert(ChurchNotesCompanion.insert(kind: kind, content: c, day: dayKey(day)));
  }

  Future<void> toggleDone(String id, bool done) =>
      (_db.update(_db.churchNotes)..where((n) => n.id.equals(id))).write(ChurchNotesCompanion(
        doneAt: Value(done ? _utc() : null),
        updatedAt: Value(_utc()),
      ));

  Future<void> deleteNote(String id) => (_db.update(_db.churchNotes)..where((n) => n.id.equals(id)))
      .write(ChurchNotesCompanion(deletedAt: Value(_utc()), updatedAt: Value(_utc())));
}
