enum PatientFrInsiResultStatus {
  success,
  notFound,
  ambiguous,
}

PatientFrInsiResultStatus patientFrInsiStatusFromCodeCr(
    String codeCr,
    ) {
  switch (codeCr) {
    case '00':
      return PatientFrInsiResultStatus.success;
    case '01':
      return PatientFrInsiResultStatus.notFound;
    case '02':
      return PatientFrInsiResultStatus.ambiguous;
    default:
      throw ArgumentError.value(
        codeCr,
        'codeCr',
        'CodeCR INSi non pris en charge',
      );
  }
}

/// A former INS returned by INSi. Never substitutes for INSACTIF.
/// Dates are kept as received, including inconsistent dates in test data.
class PatientFrInsiHistoricalIns {
  final String insNumber;
  final String insKey;
  final String insOid;
  final String? startDate;
  final String? endDate;

  const PatientFrInsiHistoricalIns({
    required this.insNumber,
    required this.insKey,
    required this.insOid,
    this.startDate,
    this.endDate,
  });
}

class PatientFrInsiResult {
  final PatientFrInsiResultStatus status;

  final String? insNumber;
  final String? insKey;
  final String? insOid;
  final List<PatientFrInsiHistoricalIns> historicalIns;

  final String? birthLastName;
  final String? birthFirstNames;
  final String? birthDate;
  final String? sexCode;
  final String? birthPlaceCode;

  const PatientFrInsiResult({
    required this.status,
    this.insNumber,
    this.insKey,
    this.insOid,
    this.historicalIns = const [],
    this.birthLastName,
    this.birthFirstNames,
    this.birthDate,
    this.sexCode,
    this.birthPlaceCode,
  });

  bool get isSuccess => status == PatientFrInsiResultStatus.success;

  bool get isNotFound => status == PatientFrInsiResultStatus.notFound;

  bool get isAmbiguous => status == PatientFrInsiResultStatus.ambiguous;

}
