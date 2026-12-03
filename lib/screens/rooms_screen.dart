import 'package:flutter/material.dart';

import '../services/db.dart';
import '../widgets/common.dart';

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key});

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  late Future<List<Rec>> _future = _load();

  Future<List<Rec>> _load() async =>
      await db.from('rooms').select().order('name');

  void _reload() => setState(() => _future = _load());

  Future<void> _edit([Rec? room]) async {
    final name = TextEditingController(text: room?['name']?.toString() ?? '');
    final cap = TextEditingController(text: room?['capacity']?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(room == null ? 'Nouvelle salle' : 'Modifier la salle'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextInput(name, 'Nom de la salle', required: true),
            TextInput(cap, 'Capacité (places)', number: true),
          ],
        ),
        actions: [
          if (room != null)
            TextButton(
              onPressed: () async {
                if (!await confirmDialog(ctx, 'Supprimer cette salle ?')) return;
                try {
                  await deleteRow('rooms', room['id'] as String);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) toast(ctx, errorText(e), error: true);
                }
              },
              child: Text('Supprimer', style: TextStyle(color: Colors.red.shade700)),
            ),
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          FilledButton(
            onPressed: () async {
              if (name.text.trim().isEmpty) return;
              try {
                await saveRow(
                  'rooms',
                  {
                    'name': name.text.trim(),
                    'capacity': int.tryParse(cap.text.trim()),
                  },
                  id: room?['id'] as String?,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) toast(ctx, errorText(e), error: true);
              }
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (ok == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Salles')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle salle'),
      ),
      body: AsyncBody<List<Rec>>(
        future: _future,
        onRetry: _reload,
        builder: (rows) {
          if (rows.isEmpty) {
            return const EmptyView(
                icon: Icons.meeting_room_outlined, text: 'Aucune salle.');
          }
          return ListView.separated(
            itemCount: rows.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final r = rows[i];
              return ListTile(
                tileColor: Colors.white,
                leading: const Icon(Icons.meeting_room),
                title: Text(r['name']?.toString() ?? ''),
                subtitle: r['capacity'] == null
                    ? null
                    : Text('${r['capacity']} places'),
                trailing: const Icon(Icons.edit, size: 20),
                onTap: () => _edit(r),
              );
            },
          );
        },
      ),
    );
  }
}
