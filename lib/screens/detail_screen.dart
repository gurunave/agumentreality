import 'package:material_ui/material_ui.dart';

import '../app_services.dart';
import '../config.dart';
import '../models/decoration.dart';
import '../services/making_photos.dart';
import '../theme.dart';
import '../widgets/materials_view.dart';
import 'ar3d_screen.dart';
import 'edit_screen.dart';
import 'making_camera_screen.dart';
import 'making_screen.dart';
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
    final messenger = ScaffoldMessenger.of(context);
    final shots = services.references.exportJson()[decorationId];
    Navigator.of(context).pop();
    await services.references.clearTaught(decorationId);
    await services.decorations.remove(decorationId);
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Text('Deleted "${decoration.name}".'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await services.decorations.save(decoration);
            if (shots != null) {
              await services.references.importJson({decorationId: shots});
            }
          },
        ),
      ),
    );
  }

  Future<void> _forget(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final shots = services.references.exportJson()[decorationId];
    await services.references.clearTaught(decorationId);
    if (shots == null) return;
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: const Text('Taught shots forgotten.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () =>
              services.references.importJson({decorationId: shots}),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        services.decorations,
        services.references,
        services.settings,
      ]),
      builder: (context, _) {
        final d = services.decorations.byId(decorationId);
        if (d == null) return const Scaffold(body: SizedBox.shrink());
        final shots = services.references.totalCount(d.id);
        final taught = services.references.taughtCount(d.id);
        final visitor = services.settings.visitor;
        final subtitle = [
          d.team,
          d.location,
        ].where((s) => s.isNotEmpty).join(' · ');
        return Scaffold(
          appBar: AppBar(
            actions: visitor
                ? null
                : [
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              EditScreen(services: services, existing: d),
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
                Text(
                  visitor
                      ? 'No materials listed yet.'
                      : 'No materials listed yet. Tap the pencil to add them.',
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
              if (!visitor || d.making.isNotEmpty) ...[
                _MakingCard(services: services, decoration: d),
                const SizedBox(height: 16),
              ],
              if (!visitor)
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
                              onPressed: () => _forget(context),
                              child: const Text('Forget taught shots'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              if (visitor)
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          Ar3dScreen(services: services, decorationId: d.id),
                    ),
                  ),
                  icon: const Icon(Icons.view_in_ar),
                  label: const Text('Open in 3D AR'),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Photos from when the decoration was being made, with add and remove.
class _MakingCard extends StatelessWidget {
  const _MakingCard({required this.services, required this.decoration});

  final AppServices services;
  final Decor decoration;

  Future<void> _add(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final name = await MakingPhotos.pickAndImport();
      if (name == null) return;
      final current = services.decorations.byId(decoration.id) ?? decoration;
      await services.decorations.save(
        current.withMaking([...current.making, name]),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text("That picture couldn't be added. $e")),
      );
    }
  }

  Future<void> _takePhotos(BuildContext context) async {
    final names = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(builder: (_) => MakingCameraScreen(services: services)),
    );
    if (names == null || names.isEmpty) return;
    final current = services.decorations.byId(decoration.id) ?? decoration;
    await services.decorations.save(
      current.withMaking([...current.making, ...names]),
    );
  }

  /// Takes the photo off the decoration. The file itself is only deleted
  /// once the chance to undo has passed.
  Future<void> _remove(BuildContext context, String name) async {
    final messenger = ScaffoldMessenger.of(context);
    final before = services.decorations.byId(decoration.id) ?? decoration;
    await services.decorations.save(
      before.withMaking([
        for (final p in before.making)
          if (p != name) p,
      ]),
    );
    var undone = false;
    final bar = messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: const Text('Photo removed.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            undone = true;
            final now = services.decorations.byId(decoration.id);
            if (now != null && !now.making.contains(name)) {
              await services.decorations.save(
                now.withMaking([...now.making, name]),
              );
            }
          },
        ),
      ),
    );
    await bar.closed;
    if (!undone) await MakingPhotos.delete(name);
  }

  @override
  Widget build(BuildContext context) {
    final visitor = services.settings.visitor;
    return Container(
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
            'Making-of photos',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            decoration.making.isEmpty && !visitor
                ? 'Add pictures of the team building it. They show on the '
                      'camera screen and in 3D AR.'
                : 'Tap a photo to see it large.',
          ),
          if (decoration.making.isNotEmpty) ...[
            const SizedBox(height: 12),
            MakingStrip(
              decoration: decoration,
              height: 84,
              onRemove: visitor ? null : (name) => _remove(context, name),
            ),
          ],
          if (!visitor) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => _takePhotos(context),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Take photos'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _add(context),
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('From gallery'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
