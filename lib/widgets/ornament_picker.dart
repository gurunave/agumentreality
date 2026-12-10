import 'package:material_ui/material_ui.dart';

import '../ar/models3d.dart';
import '../theme.dart';

/// A sideways-scrolling strip of ornaments to choose from.
class OrnamentPicker extends StatelessWidget {
  const OrnamentPicker({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final Ornament3d selected;
  final ValueChanged<Ornament3d> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 74,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: kOrnaments3d.length,
        separatorBuilder: (_, _) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          final o = kOrnaments3d[index];
          final chosen = o.id == selected.id;
          return GestureDetector(
            onTap: () => onSelect(o),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 62,
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
              decoration: BoxDecoration(
                color: chosen
                    ? kPine.withValues(alpha: 0.14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: chosen ? kPine : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Column(
                children: [
                  Expanded(child: Image.asset(o.thumb)),
                  Text(
                    o.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, height: 1.3),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
