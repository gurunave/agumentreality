import 'package:material_ui/material_ui.dart';

import '../app_services.dart';
import '../config.dart';
import '../theme.dart';
import '../widgets/materials_view.dart';
import 'ar3d_screen.dart';
import 'edit_screen.dart';
import 'pin_screen.dart';
import 'teach_screen.dart';

/// The full story of one decoration.
class DetailScreen extends StatelessWidget {
  const DetailScreen({
    super.key,
    required this.services,
    required this.decorationId,
  });

  final AppServices services;
  final String decorationId;

  Future<void> _delete(BuildContext context) async {
    final decoration = services.decorations.byId(decorationId);
    if (decoration == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${decoration.name}"?'),
        content: const Text(
          'Its details and taught shots are removed from this phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    Navigator.of(context).pop();
    await services.references.clearTaught(decorationId);
    await services.decorations.remove(decorationId);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([services.decorations, services.references]),
      builder: (context, _) {
        final d = services.decorations.byId(decorationId);
        if (d == null) return const Scaffold(body: SizedBox.shrink());
        final shots = services.references.totalCount(d.id);
        final taught = services.references.taughtCount(d.id);
        final subtitle = [
          d.team,
          d.location,
        ].where((s) => s.isNotEmpty).join(' · ');
        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => EditScreen(services: services, existing: d),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _delete(context),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            children: [
              Text(
                d.category.toUpperCase(),
                style: const TextStyle(
                  fontSize: 12,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                  color: kBerry,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                d.name,
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 15,
                    color: kInk.withValues(alpha: 0.7),
                  ),
                ),
              ],
              if (d.description.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  d.description,
                  style: const TextStyle(fontSize: 16, height: 1.45),
                ),
              ],
              const SizedBox(height: 26),
              const Text(
                'Made of',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              if (d.materials.isEmpty)
                const Text(
                  'No materials listed yet. Tap the pencil to add them.',
                )
              else ...[
                EcoMeter(decoration: d),
                const SizedBox(height: 8),
                for (final m in d.materials)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      m.recycled ? Icons.recycling : Icons.circle_outlined,
                      color: m.recycled ? kPine : kInk.withValues(alpha: 0.4),
                    ),
                    title: Text(
                      m.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: m.note.isEmpty ? null : Text(m.note),
                  ),
              ],
              const SizedBox(height: 26),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: kInk.withValues(alpha: 0.12)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Camera recognition',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      shots == 0
                          ? 'The camera does not know this decoration yet. Stand in front of it '
                                'and save about $kSuggestedShots shots from different angles.'
                          : 'Taught with $shots shots. Add more if it is slow to recognise.',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => TeachScreen(
                                services: services,
                                decorationId: d.id,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.center_focus_strong),
                          label: const Text('Teach the camera'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => Ar3dScreen(
                                services: services,
                                decorationId: d.id,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.view_in_ar),
                          label: const Text('Open in 3D AR'),
                        ),
                        if (d.materials.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => PinScreen(
                                  services: services,
                                  decorationId: d.id,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.push_pin_outlined),
                            label: const Text('Place material labels'),
                          ),
                        if (taught > 0)
                          OutlinedButton(
                            onPressed: () =>
                                services.references.clearTaught(d.id),
                            child: const Text('Forget taught shots'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
