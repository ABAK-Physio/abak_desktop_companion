import '../models/patient.dart';

/// Local list search only; does not change stored names or INSi requests.
class PatientNameSearch {
  static String _normalize(String value) {
    var result = value.toUpperCase()
        .replaceAll('Œ', 'OE')
        .replaceAll('Æ', 'AE');
    const equivalents = <String, String>{
      'ÀÁÂÃÄÅ': 'A',
      'Ç': 'C',
      'ÈÉÊË': 'E',
      'ÌÍÎÏ': 'I',
      'Ñ': 'N',
      'ÒÓÔÕÖØ': 'O',
      'ÙÚÛÜ': 'U',
      'ÝŸ': 'Y',
    };
    for (final entry in equivalents.entries) {
      for (final letter in entry.key.split('')) {
        result = result.replaceAll(letter, entry.value);
      }
    }
    return result
        .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
        .replaceAll(RegExp(r"['’‘ʼ\-\u2010-\u2015\u2212]"), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static bool matches(Patient patient, String query) {
    final normalized = _normalize(query);
    if (normalized.isEmpty) {
      return true;
    }
    final terms = normalized.split(' ');
    final names = [patient.lastName, patient.birthLastName ?? ''];
    return names.any((name) {
      final candidate = _normalize('$name ${patient.firstName}');
      return terms.every(candidate.contains);
    });
  }

  /// Preserve the original spelling when a separate birth name is displayed.
  static String? distinctBirthName(Patient patient) {
    final birthName = patient.birthLastName?.trim();
    if (birthName == null || birthName.isEmpty) {
      return null;
    }
    String comparable(String value) => value.toUpperCase()
        .replaceAll(RegExp(r'\s+'), ' ').trim();
    return comparable(birthName) == comparable(patient.lastName)
        ? null
        : birthName;
  }
}
