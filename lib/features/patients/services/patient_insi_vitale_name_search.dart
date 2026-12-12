import 'package:abak_vitale/abak_vitale.dart';

/// One reviewed Vitale search: birth name, then a different available used name.
/// Exceptions stop the operation; technical failures are never retried here.
class PatientInsiVitaleNameSearch {
  static List<String?> plan(VitaleIdentity card) {
    String? normalized(String? value) {
      final name = value?.trim().toUpperCase();
      return name == null || name.isEmpty ? null : name;
    }

    final birthName = normalized(card.insuredBirthLastName);
    final usedName = normalized(card.lastName);
    final validName = RegExp(r"^[A-Z '\-]+$");
    if (birthName != null && !validName.hasMatch(birthName)) {
      throw StateError('Nom patronymique de la carte incompatible avec INSi.');
    }
    final names = <String?>[birthName];
    if (birthName != null && usedName != null && usedName != birthName) {
      if (!validName.hasMatch(usedName)) {
        throw StateError('Nom usuel de la carte incompatible avec INSi.');
      }
      names.add(usedName);
    }
    return List.unmodifiable(names);
  }

  static Future<T> run<T>({
    required VitaleIdentity card,
    required Future<T> Function(String? name, int attemptNumber) attempt,
    required bool Function(T) isSuccess,
  }) async {
    final names = plan(card);
    late T result;
    for (var i = 0; i < names.length; i++) {
      result = await attempt(names[i], i + 1);
      if (isSuccess(result)) break;
    }
    return result;
  }
}
