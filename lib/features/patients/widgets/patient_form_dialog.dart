import 'package:flutter/material.dart';
import 'package:abak_shared/abak_shared.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import '../../../generated/l10n.dart';
import '../models/patient.dart';

class PatientFormDialog extends StatefulWidget {
  final Patient? initialPatient;

  const PatientFormDialog({super.key, this.initialPatient});

  @override
  State<PatientFormDialog> createState() => _PatientFormDialogState();
}

class _PatientFormDialogState extends State<PatientFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _lastNameController;
  late final TextEditingController _firstNameController;
  late final TextEditingController _birthDateController;

  late String _sexCode;

  bool get _isEditing => widget.initialPatient != null;

  @override
  void initState() {
    super.initState();

    final patient = widget.initialPatient;

    _lastNameController = TextEditingController(text: patient?.lastName ?? '');
    _firstNameController = TextEditingController(
      text: patient?.firstName ?? '',
    );
    _birthDateController = TextEditingController(text: '');

    _sexCode = patient?.sexCode ?? 'U';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_birthDateController.text.isEmpty) {
      _birthDateController.text = _formatIsoDateForDisplay(
        widget.initialPatient?.birthDate,
      );
    }
  }

  @override
  void dispose() {
    _lastNameController.dispose();
    _firstNameController.dispose();
    _birthDateController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final initial = widget.initialPatient;

    final patient = Patient(
      patientId: initial?.patientId ?? const Uuid().v4(),
      lastName: _lastNameController.text.trim(),
      firstName: _firstNameController.text.trim(),
      birthLastName: initial?.birthLastName,
      birthDate: _toIsoDate(_birthDateController.text),
      sexCode: _sexCode,
      nir: initial?.nir,
      createdAt: initial?.createdAt ?? now,
      updatedAt: now,
      archivedAt: initial?.archivedAt,
    );

    Navigator.of(context).pop(patient);
  }

  DateFormat get _displayDateFormat {
    final locale = Localizations.localeOf(context);

    return DateFormat.yMd(locale.toLanguageTag());
  }

  String _formatIsoDateForDisplay(String? isoDate) {
    if (isoDate == null || isoDate.trim().isEmpty) return '';

    try {
      final date = DateTime.parse(isoDate);
      return _displayDateFormat.format(date);
    } catch (_) {
      return isoDate;
    }
  }

  String? _toIsoDate(String displayDate) {
    final value = displayDate.trim();
    if (value.isEmpty) return null;

    try {
      final date = _displayDateFormat.parseStrict(value);
      return DateFormat('yyyy-MM-dd').format(date);
    } catch (_) {
      return null;
    }
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();

    DateTime initialDate = DateTime(now.year - 40, now.month, now.day);

    final existingIso = widget.initialPatient?.birthDate;
    if (existingIso != null && existingIso.isNotEmpty) {
      try {
        initialDate = DateTime.parse(existingIso);
      } catch (_) {}
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(1900),
      lastDate: now,
    );

    if (picked == null) return;

    _birthDateController.text = _displayDateFormat.format(picked);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Row(
        children: [
          Expanded(
            child: Text(
              _isEditing ? s.patientForm_editPatient : s.patientForm_newPatient,
            ),
          ),
          ContextHelpButton(
            technicalInformationLabel: S.of(context).g_helpTooltip,
            title: _isEditing
                ? s.patientForm_editPatient
                : s.patientForm_newPatient,
            content: s.patientForm_help,
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _lastNameController,
                decoration: InputDecoration(
                  labelText: s.patientForm_lastName,
                  helperText: s.patientNew_lastNameHelp,
                  helperMaxLines: 3,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return s.patientForm_lastNameRequired;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _firstNameController,
                decoration: InputDecoration(labelText: s.patientForm_firstName),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return s.patientForm_firstNameRequired;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _birthDateController,
                readOnly: true,
                decoration: InputDecoration(
                  labelText: s.patientForm_birthDate,
                  suffixIcon: Icon(Icons.calendar_today_outlined),
                ),
                onTap: _pickBirthDate,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _sexCode,
                decoration: InputDecoration(labelText: s.patientForm_sex),
                items: [
                  DropdownMenuItem(value: 'U', child: Text(s.patientForm_unspecified)),
                  DropdownMenuItem(value: 'F', child: Text(s.patientForm_female)),
                  DropdownMenuItem(value: 'M', child: Text(s.patientForm_male)),
                  DropdownMenuItem(value: 'X', child: Text(s.patientForm_other)),
                ],
                onChanged: (value) {
                  setState(() {
                    _sexCode = value ?? 'U';
                  });
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(s.patientForm_cancel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(_isEditing ? s.patientForm_save : s.patientForm_create),
        ),
      ],
    );
  }
}
