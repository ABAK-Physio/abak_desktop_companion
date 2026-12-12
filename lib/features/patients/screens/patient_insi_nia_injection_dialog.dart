import 'package:flutter/material.dart';

import '../services/patient_insi_nia_injection.dart';

/// Same notice in a real INSi result and an injected CNDA result.
class PatientInsiNiaNotice extends StatelessWidget {
  final String? oid;

  const PatientInsiNiaNotice({super.key, required this.oid});

  @override
  Widget build(BuildContext context) =>
      const ['1.2.250.1.213.1.4.9', '1.2.250.1.213.1.4.11'].contains(oid)
          ? const Text('Matricule NIA : identifiant non définitif.',
              style: TextStyle(fontWeight: FontWeight.bold))
          : const SizedBox.shrink();
}

class PatientInsiNiaInjectionDialog extends StatelessWidget {
  final PatientInsiNiaInjection injection;

  const PatientInsiNiaInjectionDialog({super.key, required this.injection});

  @override
  Widget build(BuildContext context) {
    final result = injection.result;
    return AlertDialog(
      title: const Text('Simulation CNDA 2.05 — NIA retourné'),
      content: SizedBox(
        width: 650,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Fichier officiel TEST_2.05.xml injecté. '
                  'Aucune requête créée, aucun appel réseau ni utilisation de CPS. '
                  'Preuve conservée dans l’historique ; identité inchangée.'),
              const SizedBox(height: 12),
              Text('${result.birthLastName} — ${result.birthFirstNames}'),
              Text('Naissance : ${result.birthDate} — sexe : ${result.sexCode}'),
              Text('Lieu de naissance : ${result.birthPlaceCode}'),
              const SizedBox(height: 12),
              Text('Matricule INS : ${result.insNumber} — clé ${result.insKey}'),
              Text('Autorité : ${result.insOid}'),
              const SizedBox(height: 8),
              PatientInsiNiaNotice(oid: result.insOid),
              const SizedBox(height: 12),
              const Text('Code CR : 00. Aucun rattachement de l’INS ni qualification.'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
      ],
    );
  }
}
