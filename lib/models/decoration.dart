import 'dart:ui' show Offset;

class MaterialItem {
  const MaterialItem({
    required this.name,
    this.recycled = false,
    this.note = '',
    this.pin,
  });

  final String name;

  /// True when the material is recycled, reused or otherwise eco-friendly.
  final bool recycled;
  final String note;

  /// Where this material's floating label points, as a fraction of the
  /// aiming frame (0,0 is its top-left corner). Null means automatic.
  final Offset? pin;

  MaterialItem withPin(Offset? pin) =>
      MaterialItem(name: name, recycled: recycled, note: note, pin: pin);

  factory MaterialItem.fromJson(Map<String, dynamic> json) {
    final pin = json['pin'];
    return MaterialItem(
      name: (json['name'] ?? '') as String,
      recycled: (json['recycled'] ?? false) as bool,
      note: (json['note'] ?? '') as String,
      pin: pin is List && pin.length == 2
          ? Offset((pin[0] as num).toDouble(), (pin[1] as num).toDouble())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'recycled': recycled,
    'note': note,
    if (pin != null) 'pin': [pin!.dx, pin!.dy],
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
    this.making = const [],
    this.impactValue,
    this.impactLabel = '',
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

  /// File names of photos taken while it was being made (see MakingPhotos).
  final List<String> making;

  /// Headline eco number shown in the floating bubble, for example 28 with
  /// the label "bottles saved from landfill". Optional.
  final num? impactValue;
  final String impactLabel;

  int get recycledCount => materials.where((m) => m.recycled).length;

  Decor withMaterials(List<MaterialItem> materials) => Decor(
    id: id,
    name: name,
    category: category,
    team: team,
    location: location,
    description: description,
    materials: materials,
    photos: photos,
    making: making,
    impactValue: impactValue,
    impactLabel: impactLabel,
  );

  Decor withMaking(List<String> making) => Decor(
    id: id,
    name: name,
    category: category,
    team: team,
    location: location,
    description: description,
    materials: materials,
    photos: photos,
    making: making,
    impactValue: impactValue,
    impactLabel: impactLabel,
  );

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
    making: [for (final p in (json['making'] ?? const []) as List) p as String],
    impactValue: json['impactValue'] as num?,
    impactLabel: (json['impactLabel'] ?? '') as String,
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
    if (making.isNotEmpty) 'making': making,
    if (impactValue != null) 'impactValue': impactValue,
    if (impactLabel.isNotEmpty) 'impactLabel': impactLabel,
  };
}
