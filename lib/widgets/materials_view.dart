import 'package:material_ui/material_ui.dart';

import '../models/decoration.dart';
import '../theme.dart';

/// "3 of 4 materials recycled or reused" with a bar.
class EcoMeter extends StatelessWidget {
  const EcoMeter({super.key, required this.decoration});

  final Decor decoration;

  @override
  Widget build(BuildContext context) {
    final total = decoration.materials.length;
    if (total == 0) return const SizedBox.shrink();
    final recycled = decoration.recycledCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$recycled of $total materials recycled or reused',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: kPine,
          ),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: recycled / total,
            minHeight: 6,
            color: kPine,
            backgroundColor: kPine.withValues(alpha: 0.15),
          ),
        ),
      ],
    );
  }
}

class MaterialChip extends StatelessWidget {
  const MaterialChip({super.key, required this.material});

  final MaterialItem material;

  @override
  Widget build(BuildContext context) {
    final color = material.recycled ? kPine : kInk;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: material.recycled ? kPine.withValues(alpha: 0.10) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (material.recycled) ...[
            const Icon(Icons.recycling, size: 15, color: kPine),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              material.name,
              style: TextStyle(
                fontSize: 13,
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
