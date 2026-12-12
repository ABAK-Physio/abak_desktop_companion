import 'package:flutter/material.dart';

import '../services/patient_insi_other_regime_injection.dart';

class PatientInsiOtherRegimeInjectionDialog extends StatelessWidget {
  final PatientInsiOtherRegimeInjection injection;

  const PatientInsiOtherRegimeInjectionDialog({super.key, required this.injection});

  @override
  Widget build(BuildContext context) {
    final result = injection.result;
    return AlertDialog(
      title: Text('Simulation CNDA 2.08 — cas ${injection.testCase}'),
      content: SizedBox(
        width: 650,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Fichier officiel ${injection.fileName} injecté. '
                  'Aucune requête créée, aucun appel réseau ni utilisation de CPS. '
                  'Preuve conservée dans l’historique ; identité inchangée.'),
              const SizedBox(height: 12),
              Text('${result.birthLastName} — ${result.birthFirstNames}'),
              Text('Naissance : ${result.birthDate} — sexe : ${result.sexCode}'),
              Text('Lieu de naissance : ${result.birthPlaceCode}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Text('INS actif : ${result.insNumber} — clé ${result.insKey}'),
              Text('Autorité : ${result.insOid}'),
              const SizedBox(height: 12),
              Text('INS historisées : ${result.historicalIns.length}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              for (final historical in result.historicalIns)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Matricule INS historisé : ${historical.insNumber} — clé ${historical.insKey}'
                      '\nAutorité : ${historical.insOid}'
                      '\nDate de début reçue : ${historical.startDate ?? 'Non fournie'}'
                      '\nDate de fin reçue : ${historical.endDate ?? 'Non fournie'}'),
                ),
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
