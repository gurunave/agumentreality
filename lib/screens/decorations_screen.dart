import 'package:material_ui/material_ui.dart';

import '../app_services.dart';
import '../models/decoration.dart';
import '../services/backup.dart';
import '../theme.dart';
import 'detail_screen.dart';
import 'edit_screen.dart';

/// Every decoration, grouped by competition category.
class DecorationsScreen extends StatelessWidget {
  const DecorationsScreen({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final visitor = services.settings.visitor;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Decorations'),
        actions: visitor
            ? null
            : [
                PopupMenuButton<String>(
                  tooltip: 'Copy to another device',
                  icon: const Icon(Icons.devices),
                  onSelected: (value) => value == 'send'
                      ? _sendBackup(context, services)
                      : _loadBackup(context, services),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'send',
                      child: Text('Send everything to another device'),
                    ),
                    PopupMenuItem(
                      value: 'load',
                      child: Text('Load a file from another device'),
                    ),
                  ],
                ),
              ],
      ),
      floatingActionButton: visitor
          ? null
          : FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EditScreen(services: services),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Add decoration'),
            ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          services.decorations,
          services.references,
        ]),
        builder: (context, _) {
          final items = services.decorations.items;
          if (items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'No decorations yet. Tap "Add decoration" to create the first one.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final categories = <String>[
            ...services.decorations.categories,
            ...{for (final d in items) d.category}
                .where((c) => !services.decorations.categories.contains(c)),
          ];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              for (final category in categories)
                if (items.any((d) => d.category == category)) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
                    child: Text(
                      category.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 12,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                        color: kBerry,
                      ),
                    ),
                  ),
                  for (final d in items.where((d) => d.category == category))
                    _DecorationTile(services: services, decoration: d),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _DecorationTile extends StatelessWidget {
  const _DecorationTile({required this.services, required this.decoration});

  final AppServices services;
  final Decor decoration;

  @override
  Widget build(BuildContext context) {
    final shots = services.references.totalCount(decoration.id);
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: kInk.withValues(alpha: 0.12)),
      ),
      child: ListTile(
        title: Text(
          decoration.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          [
            if (decoration.team.isNotEmpty) decoration.team,
            shots == 0
                ? 'Camera not taught yet'
                : 'Camera taught with $shots shots',
          ].join('\n'),
        ),
        isThreeLine: decoration.team.isNotEmpty,
        trailing: Icon(
          shots == 0 ? Icons.visibility_off_outlined : Icons.visibility,
          color: shots == 0 ? kInk.withValues(alpha: 0.4) : kPine,
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                DetailScreen(services: services, decorationId: decoration.id),
          ),
        ),
      ),
    );
  }
}

Future<void> _sendBackup(BuildContext context, AppServices services) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await shareBackup(services);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not share: $e')));
  }
}

Future<void> _loadBackup(BuildContext context, AppServices services) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final summary = await pickAndRestoreBackup(services);
    if (summary == null) return;
    messenger.showSnackBar(SnackBar(content: Text(summary)));
  } catch (e) {
    messenger.showSnackBar(
      const SnackBar(content: Text('That file is not a Decor Lens data file.')),
    );
  }
}
