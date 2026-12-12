import 'package:material_ui/material_ui.dart';

import '../app_services.dart';
import '../models/decoration.dart';
import '../theme.dart';

class _MaterialDraft {
  _MaterialDraft([MaterialItem? item])
    : name = TextEditingController(text: item?.name ?? ''),
      note = TextEditingController(text: item?.note ?? ''),
      recycled = item?.recycled ?? true,
      pin = item?.pin;

  final TextEditingController name;
  final TextEditingController note;
  bool recycled;
  final Offset? pin;

  void dispose() {
    name.dispose();
    note.dispose();
  }
}

/// Add a decoration or edit an existing one.
class EditScreen extends StatefulWidget {
  const EditScreen({super.key, required this.services, this.existing});

  final AppServices services;
  final Decor? existing;

  @override
  State<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends State<EditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _team = TextEditingController(text: widget.existing?.team ?? '');
  late final _location = TextEditingController(
    text: widget.existing?.location ?? '',
  );
  late final _description = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late final _impactValue = TextEditingController(
    text: widget.existing?.impactValue?.toString() ?? '',
  );
  late final _impactLabel = TextEditingController(
    text: widget.existing?.impactLabel ?? '',
  );
  late String? _category = widget.existing?.category;
  late final List<_MaterialDraft> _materials = [
    for (final m in widget.existing?.materials ?? const <MaterialItem>[])
      _MaterialDraft(m),
  ];

  @override
  void dispose() {
    for (final c in [
      _name,
      _team,
      _location,
      _description,
      _impactValue,
      _impactLabel,
    ]) {
      c.dispose();
    }
    for (final m in _materials) {
      m.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final store = widget.services.decorations;
    await store.save(
      Decor(
        id: widget.existing?.id ?? store.newId(),
        name: _name.text.trim(),
        category: _category!,
        team: _team.text.trim(),
        location: _location.text.trim(),
        description: _description.text.trim(),
        materials: [
          for (final m in _materials)
            if (m.name.text.trim().isNotEmpty)
              MaterialItem(
                name: m.name.text.trim(),
                recycled: m.recycled,
                note: m.note.text.trim(),
                pin: m.pin,
              ),
        ],
        photos: widget.existing?.photos ?? const [],
        making: widget.existing?.making ?? const [],
        impactValue: num.tryParse(_impactValue.text.trim()),
        impactLabel: _impactLabel.text.trim(),
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final categories = <String>{
      ...widget.services.decorations.categories,
      ?_category,
    }.toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null ? 'Add decoration' : 'Edit decoration',
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Give the decoration a name'
                  : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _category,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final c in categories)
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (v) => setState(() => _category = v),
              validator: (v) => v == null ? 'Choose a category' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _team,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Team'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _location,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Where it is'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _description,
              textCapitalization: TextCapitalization.sentences,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Story',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 26),
            const Text(
              'Eco headline',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Optional. A number that floats above the decoration, such as 28 '
              '"bottles saved from landfill". Left empty, it shows the share of '
              'recycled materials.',
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 96,
                  child: TextFormField(
                    controller: _impactValue,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Number'),
                    validator: (v) =>
                        (v == null ||
                            v.trim().isEmpty ||
                            num.tryParse(v.trim()) != null)
                        ? null
                        : 'Digits only',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _impactLabel,
                    decoration: const InputDecoration(
                      labelText: 'What it counts',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 26),
            const Text(
              'Made of',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            for (final m in _materials)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.fromLTRB(12, 12, 4, 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kInk.withValues(alpha: 0.15)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: m.name,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              labelText: 'Material',
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove material',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            _materials.remove(m);
                            m.dispose();
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: TextField(
                        controller: m.note,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Where it came from (optional)',
                        ),
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: const EdgeInsets.only(right: 4),
                      title: const Text('Recycled or reused'),
                      value: m.recycled,
                      onChanged: (v) => setState(() => m.recycled = v),
                    ),
                  ],
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () =>
                    setState(() => _materials.add(_MaterialDraft())),
                icon: const Icon(Icons.add),
                label: const Text('Add material'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
