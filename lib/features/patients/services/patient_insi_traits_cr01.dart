import 'patient_insi_cr01_injection.dart';
import 'patient_insi_given_names_search.dart';

enum PatientInsiTraitsCr01Mode { firstResponse, allResponses }

/// Uses the normal ordered search; only the selected response transport changes.
class PatientInsiTraitsCr01 {
  static String notice(PatientInsiTraitsCr01Mode mode) =>
      mode == PatientInsiTraitsCr01Mode.firstResponse
          ? 'Scénario CNDA 2.07 cas 1 : la première requête est construite et signée, '
              'non transmise ; REP_CR01.xml est injecté. Les recherches suivantes '
              'interrogent réellement le serveur de test. Arrêt sur une identité unique.'
          : 'Simulation CNDA 2.07 cas 2 : chaque requête est construite et signée, '
              'non transmise ; REP_CR01.xml est injecté à chaque étape. Aucun appel réseau.';

  static Future<T> run<T>({
    required List<String> firstNames,
    PatientInsiTraitsCr01Mode? mode,
    required Future<T> Function(String name, PatientInsiCr01Injection? injection,
        String? variant) attempt,
    required bool Function(T result) isSuccess,
  }) {
    var index = 0;
    final fixture = mode == null ? null : PatientInsiCr01Injection.officialFixture();
    return PatientInsiGivenNamesSearch.run<T>(
      firstNames: firstNames,
      attempt: (name) {
        index++;
        final injected = mode == PatientInsiTraitsCr01Mode.allResponses ||
            (mode == PatientInsiTraitsCr01Mode.firstResponse && index == 1);
        final variant = mode == null ? null
            : '$index — prénom : $name — ${injected ? 'CR 01 injecté, non transmis' : 'appel serveur de test'}';
        return attempt(name, injected ? fixture : null, variant);
      },
      isSuccess: isSuccess,
    );
  }
}
