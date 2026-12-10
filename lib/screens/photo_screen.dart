import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../theme.dart';

/// Shows a photo taken in decorate mode and lets the visitor share it.
class PhotoScreen extends StatelessWidget {
  const PhotoScreen({super.key, required this.png});

  final Uint8List png;

  Future<void> _share(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/decor-lens-${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(png);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: 'Made with Decor Lens',
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text("The photo couldn't be shared. $e")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPineDeep,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.memory(png, fit: BoxFit.contain),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: kCream),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Back to camera'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: kCream,
                      foregroundColor: kPine,
                    ),
                    onPressed: () => _share(context),
                    icon: const Icon(Icons.ios_share),
                    label: const Text('Save or share'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
