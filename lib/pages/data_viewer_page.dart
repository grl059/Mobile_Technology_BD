import 'dart:convert';

import 'package:flutter/material.dart';

import '../state/app_db.dart';

class DataViewerPage extends StatefulWidget {
  const DataViewerPage({super.key});

  @override
  State<DataViewerPage> createState() => _DataViewerPageState();
}

class _DataViewerPageState extends State<DataViewerPage> {
  // Never display password material.
  static const _hidden = {'salt', 'hash'};

  late Future<Map<String, List<Map<String, String>>>> _data = _load();

  Future<Map<String, List<Map<String, String>>>> _load() async {
    final db = await AppDb.open();
    return {
      'accounts': _flatten(await db.rows('accounts')),
      'entries': _flatten(await db.rows('entries')),
    };
  }

  /// Turns each DB row into plain columns; the `json` column is expanded
  /// into its own keys (name, mood, note, ...).
  List<Map<String, String>> _flatten(List<Map<String, Object?>> rows) {
    return rows.map((r) {
      final out = <String, String>{};
      r.forEach((k, v) {
        if (k == 'json') {
          try {
            final m = jsonDecode(v as String) as Map<String, dynamic>;
            m.forEach((jk, jv) {
              if (!_hidden.contains(jk)) out[jk] = '$jv';
            });
          } catch (_) {
            out['json'] = '$v';
          }
        } else {
          out[k] = '$v';
        }
      });
      return out;
    }).toList();
  }

  Widget _table(String title, List<Map<String, String>> data) {
    final cols = <String>[];
    for (final row in data) {
      for (final k in row.keys) {
        if (!cols.contains(k)) cols.add(k);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text('$title (${data.length})',
              style: Theme.of(context).textTheme.titleMedium),
        ),
        if (data.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('No data'),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [for (final c in cols) DataColumn(label: Text(c))],
              rows: [
                for (final row in data)
                  DataRow(cells: [
                    for (final c in cols) DataCell(Text(row[c] ?? '')),
                  ]),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Database data'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => _data = _load()),
          ),
        ],
      ),
      body: FutureBuilder<Map<String, List<Map<String, String>>>>(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final d = snap.data!;
          return ListView(
            children: [
              _table('accounts', d['accounts']!),
              _table('entries', d['entries']!),
            ],
          );
        },
      ),
    );
  }
}
