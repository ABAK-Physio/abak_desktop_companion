import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/patient_fr_insi_result.dart';
import 'patient_fr_insi_result_parser.dart';

/// Exact CNDA response fixture, never a source of applied patient identities.
class PatientInsiHistoricalInjection {
  static const fileName = 'TEST_2.04_cas2.xml';
  static const fileHash =
      '38adaa5ce653126c392f74d5e9438eb60caaa58ab0fcdbece22a028dcbe3ea5f';
  static const _fixtureBase64 = 'PD94bWwgdmVyc2lvbj0iMS4wIiBlbmNvZGluZz0iVVRGLTgiPz4NCjxzb2FwOkVudmVsb3BlIHhtbG5zOnNvYXA9Imh0dHA6Ly93d3cudzMub3JnLzIwMDMvMDUvc29hcC1lbnZlbG9wZSI+DQoJPFM6Qm9keSB4bWxuczpTPSJodHRwOi8vd3d3LnczLm9yZy8yMDAzLzA1L3NvYXAtZW52ZWxvcGUiPg0KCQk8bnMyOlJFU1VMVEFUIHhtbG5zOm5zMz0iaHR0cDovL3d3dy5jbmFtdHMuZnIvSU5TaVJlY1ZpdCIgeG1sbnM6bnMyPSJodHRwOi8vd3d3LmNuYW10cy5mci9JTlNpUmVzdWx0YXQiIHhtbG5zPSJodHRwOi8vd3d3LmNuYW10cy5mci9JTlNpUmVjU2FucyIgPg0KCQkJPG5zMjpDUj4NCgkJCQk8bnMyOkNvZGVDUj4wMDwvbnMyOkNvZGVDUj4NCgkJCQk8bnMyOkxpYmVsbGVDUj5PSzwvbnMyOkxpYmVsbGVDUj4NCgkJCTwvbnMyOkNSPg0KCQkJPG5zMjpJTkRJVklEVT4NCgkJCQk8bnMyOklOU0FDVElGPg0KCQkJCQk8bnMyOklkSW5kaXZpZHU+DQoJCQkJCQk8bnMyOk51bUlkZW50aWZpYW50PjEwOTA3NjMyMjA4MzQ8L25zMjpOdW1JZGVudGlmaWFudD4NCgkJCQkJCTxuczI6Q2xlPjg5PC9uczI6Q2xlPg0KCQkJCQk8L25zMjpJZEluZGl2aWR1Pg0KCQkJCQk8bnMyOk9JRD4xLjIuMjUwLjEuMjEzLjEuNC44PC9uczI6T0lEPg0KCQkJCTwvbnMyOklOU0FDVElGPg0KCQkJCTxuczI6SU5TSElTVE8+DQoJCQkJCTxuczI6SWRJbmRpdmlkdT4NCgkJCQkJCTxuczI6TnVtSWRlbnRpZmlhbnQ+MjA5MDc2MzIyMDgzNDwvbnMyOk51bUlkZW50aWZpYW50Pg0KCQkJCQkJPG5zMjpDbGU+Mzk8L25zMjpDbGU+DQoJCQkJCQk8bnMyOlR5cGVNYXRyaWN1bGU+TklSPC9uczI6VHlwZU1hdHJpY3VsZT4NCgkJCQkJPC9uczI6SWRJbmRpdmlkdT4NCgkJCQkJPG5zMjpPSUQ+MS4yLjI1MC4xLjIxMy4xLjQuODwvbnMyOk9JRD4NCgkJCQk8L25zMjpJTlNISVNUTz4NCgkJCQk8bnMyOklOU0hJU1RPPg0KCQkJCQk8bnMyOklkSW5kaXZpZHU+DQoJCQkJCQk8bnMyOk51bUlkZW50aWZpYW50PjIwOTA2NjMyMjAxMjM8L25zMjpOdW1JZGVudGlmaWFudD4NCgkJCQkJCTxuczI6Q2xlPjU1PC9uczI6Q2xlPg0KCQkJCQkJPG5zMjpUeXBlTWF0cmljdWxlPk5JUjwvbnMyOlR5cGVNYXRyaWN1bGU+DQoJCQkJCTwvbnMyOklkSW5kaXZpZHU+DQoJCQkJCTxuczI6T0lEPjEuMi4yNTAuMS4yMTMuMS40Ljg8L25zMjpPSUQ+DQoJCQkJPC9uczI6SU5TSElTVE8+DQoJCQkJPG5zMjpUSVE+DQoJCQkJCTxuczI6Tm9tTmFpc3NhbmNlPkVDRVRJTlNJPC9uczI6Tm9tTmFpc3NhbmNlPg0KCQkJCQk8bnMyOkxpc3RlUHJlbm9tPlBJRVJSRS1BTEFJTiBNVVJJRUwgRkxPUklBTlQ8L25zMjpMaXN0ZVByZW5vbT4NCgkJCQkJPG5zMjpTZXhlPk08L25zMjpTZXhlPg0KCQkJCQk8bnMyOkRhdGVOYWlzc2FuY2U+MjAwOS0wNy0xNDwvbnMyOkRhdGVOYWlzc2FuY2U+DQoJCQkJCTxuczI6TGlldU5haXNzYW5jZT42MzIyMDwvbnMyOkxpZXVOYWlzc2FuY2U+DQoJCQkJPC9uczI6VElRPg0KCQkJPC9uczI6SU5ESVZJRFU+DQoJCTwvbnMyOlJFU1VMVEFUPg0KCTwvUzpCb2R5Pg0KPC9zb2FwOkVudmVsb3BlPg==';

  final String xml;
  final PatientFrInsiResult result;

  const PatientInsiHistoricalInjection._(this.xml, this.result);

  factory PatientInsiHistoricalInjection.officialFixture() =>
      PatientInsiHistoricalInjection.decode(base64Decode(_fixtureBase64));

  factory PatientInsiHistoricalInjection.decode(List<int> bytes) {
    if (bytes.length > 65536 || sha256.convert(bytes).toString() != fileHash) {
      throw StateError('Le fichier ne correspond pas au XML officiel du test 2.04 cas 2.');
    }
    final xml = utf8.decode(bytes);
    final result = const PatientFrInsiResultParser().parseXml(xml);
    if (!result.isSuccess || result.historicalIns.length != 2) {
      throw StateError('La réponse CNDA ne contient pas les deux INS historisées attendues.');
    }
    return PatientInsiHistoricalInjection._(xml, result);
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
