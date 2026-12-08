import 'package:flutter/material.dart';

import '../models/account.dart';

class FitProfileEditorSheet extends StatefulWidget {
  const FitProfileEditorSheet({this.initialProfile, super.key});

  final FitProfile? initialProfile;

  @override
  State<FitProfileEditorSheet> createState() => _FitProfileEditorSheetState();
}

class _FitProfileEditorSheetState extends State<FitProfileEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _chestController;
  late final TextEditingController _waistController;
  late final TextEditingController _hipsController;
  late final TextEditingController _heightController;
  late String _preferredFit;

  @override
  void initState() {
    super.initState();
    final profile = widget.initialProfile;
    _chestController = _controller(profile?.chestCm);
    _waistController = _controller(profile?.waistCm);
    _hipsController = _controller(profile?.hipsCm);
    _heightController = _controller(profile?.heightCm);
    _preferredFit = profile?.preferredFit ?? 'regular';
  }

  TextEditingController _controller(double? value) =>
      TextEditingController(text: value == null ? '' : '$value');

  @override
  void dispose() {
    _chestController.dispose();
    _waistController.dispose();
    _hipsController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  double? _read(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : double.parse(value);
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final profile = FitProfile(
      chestCm: _read(_chestController),
      waistCm: _read(_waistController),
      hipsCm: _read(_hipsController),
      heightCm: _read(_heightController),
      preferredFit: _preferredFit,
    );
    if (!profile.hasMeasurements) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter at least one body measurement.')),
      );
      return;
    }
    Navigator.of(context).pop(profile);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: ListView(
          shrinkWrap: true,
          children: [
            const Text(
              'My Fit Profile',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Measurements stay in cm and are used to estimate garment fit.',
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
            const SizedBox(height: 16),
            for (final entry in [
              ('Chest', _chestController),
              ('Waist', _waistController),
              ('Hips', _hipsController),
              ('Height', _heightController),
            ]) ...[
              TextFormField(
                controller: entry.$2,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: '${entry.$1} (cm)',
                  suffixText: 'cm',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return null;
                  final measurement = double.tryParse(value);
                  if (measurement == null || measurement <= 0) {
                    return 'Enter a positive measurement.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),
            ],
            DropdownButtonFormField<String>(
              initialValue: _preferredFit,
              decoration: const InputDecoration(labelText: 'Preferred fit'),
              items: const [
                DropdownMenuItem(value: 'slim', child: Text('Slim')),
                DropdownMenuItem(value: 'regular', child: Text('Regular')),
                DropdownMenuItem(value: 'relaxed', child: Text('Relaxed')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _preferredFit = value);
              },
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _save,
              child: const Text('Save fit profile'),
            ),
          ],
        ),
      ),
    ),
  );
}
