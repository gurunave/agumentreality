class MaterialItem {
  const MaterialItem({
    required this.name,
    this.recycled = false,
    this.note = '',
  });

  final String name;

  /// True when the material is recycled, reused or otherwise eco-friendly.
  final bool recycled;
  final String note;

  factory MaterialItem.fromJson(Map<String, dynamic> json) => MaterialItem(
    name: (json['name'] ?? '') as String,
    recycled: (json['recycled'] ?? false) as bool,
    note: (json['note'] ?? '') as String,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'recycled': recycled,
    'note': note,
  };
}

class Decor {
  const Decor({
    required this.id,
    required this.name,
    required this.category,
    this.team = '',
    this.location = '',
    this.description = '',
    this.materials = const [],
    this.photos = const [],
  });

  final String id;
  final String name;
  final String category;
  final String team;
  final String location;
  final String description;
  final List<MaterialItem> materials;

  /// File names of bundled reference photos in assets/decorations/photos/.
  final List<String> photos;

  int get recycledCount => materials.where((m) => m.recycled).length;

  factory Decor.fromJson(Map<String, dynamic> json) => Decor(
    id: json['id'] as String,
    name: (json['name'] ?? '') as String,
    category: (json['category'] ?? '') as String,
    team: (json['team'] ?? '') as String,
    location: (json['location'] ?? '') as String,
    description: (json['description'] ?? '') as String,
    materials: [
      for (final m in (json['materials'] ?? const []) as List)
        MaterialItem.fromJson(m as Map<String, dynamic>),
    ],
    photos: [for (final p in (json['photos'] ?? const []) as List) p as String],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'team': team,
    'location': location,
    'description': description,
    'materials': [for (final m in materials) m.toJson()],
    'photos': photos,
  };
}
