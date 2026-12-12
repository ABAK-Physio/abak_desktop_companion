import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/patient_fr_insi_result.dart';
import 'patient_fr_insi_result_parser.dart';

/// Exact CNDA response fixture, never a source of applied patient identities.
class PatientInsiNiaInjection {
  static const fileName = 'TEST_2.05.xml';
  static const fileHash =
      'ff374a4383d764afa2e7a6bab75e2a9fe74234cb57c7e4798ed9d44641ee4b4a';
  static const _fixtureBase64 = 'PD94bWwgdmVyc2lvbj0iMS4wIiBlbmNvZGluZz0iVVRGLTgiPz4NCjxzb2FwOkVudmVsb3BlIHhtbG5zOnNvYXA9Imh0dHA6Ly93d3cudzMub3JnLzIwMDMvMDUvc29hcC1lbnZlbG9wZSI+DQoJPFM6Qm9keSB4bWxuczpTPSJodHRwOi8vd3d3LnczLm9yZy8yMDAzLzA1L3NvYXAtZW52ZWxvcGUiPg0KCQk8bnMyOlJFU1VMVEFUIHhtbG5zOm5zMz0iaHR0cDovL3d3dy5jbmFtdHMuZnIvSU5TaVJlY1ZpdCIgeG1sbnM6bnMyPSJodHRwOi8vd3d3LmNuYW10cy5mci9JTlNpUmVzdWx0YXQiIHhtbG5zPSJodHRwOi8vd3d3LmNuYW10cy5mci9JTlNpUmVjU2FucyIgPg0KCQkJPG5zMjpDUj4NCgkJCQk8bnMyOkNvZGVDUj4wMDwvbnMyOkNvZGVDUj4NCgkJCQk8bnMyOkxpYmVsbGVDUj5PSzwvbnMyOkxpYmVsbGVDUj4NCgkJCTwvbnMyOkNSPg0KCQkJPG5zMjpJTkRJVklEVT4NCgkJCQk8bnMyOklOU0FDVElGPg0KCQkJCQk8bnMyOklkSW5kaXZpZHU+DQoJCQkJCQk8bnMyOk51bUlkZW50aWZpYW50PjEwOTA3NjMyMjA4ODg8L25zMjpOdW1JZGVudGlmaWFudD4NCgkJCQkJCTxuczI6Q2xlPjM1PC9uczI6Q2xlPg0KCQkJCQk8L25zMjpJZEluZGl2aWR1Pg0KCQkJCQk8bnMyOk9JRD4xLjIuMjUwLjEuMjEzLjEuNC45PC9uczI6T0lEPjwhLS0gT0lEIE5JQSAtLT4NCgkJCQk8L25zMjpJTlNBQ1RJRj4NCgkJCQk8bnMyOlRJUT4NCgkJCQkJPG5zMjpOb21OYWlzc2FuY2U+UFJPVklTT0lSRTwvbnMyOk5vbU5haXNzYW5jZT4NCgkJCQkJPG5zMjpMaXN0ZVByZW5vbT5NQVRSSUNVTEU8L25zMjpMaXN0ZVByZW5vbT4NCgkJCQkJPG5zMjpTZXhlPk08L25zMjpTZXhlPg0KCQkJCQk8bnMyOkRhdGVOYWlzc2FuY2U+MjAwOS0wNy0wMTwvbnMyOkRhdGVOYWlzc2FuY2U+DQoJCQkJCTxuczI6TGlldU5haXNzYW5jZT42MzIyMDwvbnMyOkxpZXVOYWlzc2FuY2U+DQoJCQkJPC9uczI6VElRPg0KCQkJPC9uczI6SU5ESVZJRFU+DQoJCTwvbnMyOlJFU1VMVEFUPg0KCTwvUzpCb2R5Pg0KPC9zb2FwOkVudmVsb3BlPg==';

  final String xml;
  final PatientFrInsiResult result;

  const PatientInsiNiaInjection._(this.xml, this.result);

  factory PatientInsiNiaInjection.officialFixture() =>
      PatientInsiNiaInjection.decode(base64Decode(_fixtureBase64));

  factory PatientInsiNiaInjection.decode(List<int> bytes) {
    if (bytes.length > 65536 || sha256.convert(bytes).toString() != fileHash) {
      throw StateError('Le fichier ne correspond pas au XML officiel du test 2.05.');
    }
    final xml = utf8.decode(bytes);
    final result = const PatientFrInsiResultParser().parseXml(xml);
    if (!result.isSuccess || result.insOid != '1.2.250.1.213.1.4.9') {
      throw StateError('La réponse CNDA ne contient pas le NIA attendu.');
    }
    return PatientInsiNiaInjection._(xml, result);
  }

  Map<String, Object?> toEvidence() => {
    'source': fileName,
    'sourceHash': fileHash,
    'simulation': true,
    'networkCall': false,
    'requestCreated': false,
    'responseXml': xml,
    'codeCR': '00',
  };
}
