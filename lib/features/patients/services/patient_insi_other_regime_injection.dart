import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/patient_fr_insi_result.dart';
import 'patient_fr_insi_result_parser.dart';

/// Exact CNDA response fixtures, retained separately from applied identities.
class PatientInsiOtherRegimeInjection {
  static const fileHashes = {
    1: 'c4faf1ce6e72502444ae57045600ccee774016ac0065a33309dbc5952c8c3e0c',
    2: '980b9ac13ffbf512b80669dff3e06c27bd1a71a05ae77b6ca5c926a4a9131487',
  };
  static const _fixtures = {
    1: 'PD94bWwgdmVyc2lvbj0iMS4wIiBlbmNvZGluZz0iVVRGLTgiPz4NCjwhLS0gZWRpdGVkIHdpdGggWE1MU3B5IHYyMDEwIHJlbC4gMyAoaHR0cDovL3d3dy5hbHRvdmEuY29tKSBieSBhZ2VudCBDTkRBIChDRU5UUkUgTkFUSU9OQUwgREUgREVQT1QgQUdSRUUpIC0tPg0KPHNvYXA6RW52ZWxvcGUgeG1sbnM6c29hcD0iaHR0cDovL3d3dy53My5vcmcvMjAwMy8wNS9zb2FwLWVudmVsb3BlIj4NCgk8UzpCb2R5IHhtbG5zOlM9Imh0dHA6Ly93d3cudzMub3JnLzIwMDMvMDUvc29hcC1lbnZlbG9wZSI+DQoJCTxuczI6UkVTVUxUQVQgeG1sbnM6bnMzPSJodHRwOi8vd3d3LmNuYW10cy5mci9JTlNpUmVjVml0IiB4bWxuczpuczI9Imh0dHA6Ly93d3cuY25hbXRzLmZyL0lOU2lSZXN1bHRhdCIgeG1sbnM9Imh0dHA6Ly93d3cuY25hbXRzLmZyL0lOU2lSZWNTYW5zIiA+DQoJCQk8bnMyOkNSPg0KCQkJCTxuczI6Q29kZUNSPjAwPC9uczI6Q29kZUNSPg0KCQkJCTxuczI6TGliZWxsZUNSPk9LPC9uczI6TGliZWxsZUNSPg0KCQkJPC9uczI6Q1I+DQoJCQk8bnMyOklORElWSURVPg0KCQkJCTxuczI6SU5TQUNUSUY+DQoJCQkJCTxuczI6SWRJbmRpdmlkdT4NCgkJCQkJCTxuczI6TnVtSWRlbnRpZmlhbnQ+MTgwMDMyQjAyMDQwMTwvbnMyOk51bUlkZW50aWZpYW50Pg0KCQkJCQkJPG5zMjpDbGU+MjM8L25zMjpDbGU+DQoJCQkJCTwvbnMyOklkSW5kaXZpZHU+DQoJCQkJCTxuczI6T0lEPjEuMi4yNTAuMS4yMTMuMS40Ljg8L25zMjpPSUQ+DQoJCQkJPC9uczI6SU5TQUNUSUY+DQoJCQkJPG5zMjpJTlNISVNUTz4NCgkJCQkJPG5zMjpJZEluZGl2aWR1Pg0KCQkJCQkJPG5zMjpOdW1JZGVudGlmaWFudD4xODAwMzJCMDIwNDAxPC9uczI6TnVtSWRlbnRpZmlhbnQ+DQoJCQkJCQk8bnMyOkNsZT4yMzwvbnMyOkNsZT4NCgkJCQkJPC9uczI6SWRJbmRpdmlkdT4NCgkJCQkJPG5zMjpPSUQ+MS4yLjI1MC4xLjIxMy4xLjQuODwvbnMyOk9JRD4NCgkJCQk8L25zMjpJTlNISVNUTz4NCgkJCQk8bnMyOlRJUT4NCgkJCQkJPG5zMjpOb21OYWlzc2FuY2U+Q09SU0U8L25zMjpOb21OYWlzc2FuY2U+DQoJCQkJCTxuczI6TGlzdGVQcmVub20+QU5USE9OWTwvbnMyOkxpc3RlUHJlbm9tPg0KCQkJCQk8bnMyOlNleGU+TTwvbnMyOlNleGU+DQoJCQkJCTxuczI6RGF0ZU5haXNzYW5jZT4xOTgwLTAzLTAyPC9uczI6RGF0ZU5haXNzYW5jZT4NCgkJCQkJPG5zMjpMaWV1TmFpc3NhbmNlPjJCMDIwPC9uczI6TGlldU5haXNzYW5jZT4NCgkJCQk8L25zMjpUSVE+DQoJCQk8L25zMjpJTkRJVklEVT4NCgkJPC9uczI6UkVTVUxUQVQ+DQoJPC9TOkJvZHk+DQo8L3NvYXA6RW52ZWxvcGU+DQo=',
    2: 'PD94bWwgdmVyc2lvbj0iMS4wIiBlbmNvZGluZz0iVVRGLTgiPz4NCjxzb2FwOkVudmVsb3BlIHhtbG5zOnNvYXA9Imh0dHA6Ly93d3cudzMub3JnLzIwMDMvMDUvc29hcC1lbnZlbG9wZSI+DQoJPFM6Qm9keSB4bWxuczpTPSJodHRwOi8vd3d3LnczLm9yZy8yMDAzLzA1L3NvYXAtZW52ZWxvcGUiPg0KCQk8bnMyOlJFU1VMVEFUIHhtbG5zOm5zMz0iaHR0cDovL3d3dy5jbmFtdHMuZnIvSU5TaVJlY1ZpdCIgeG1sbnM6bnMyPSJodHRwOi8vd3d3LmNuYW10cy5mci9JTlNpUmVzdWx0YXQiIHhtbG5zPSJodHRwOi8vd3d3LmNuYW10cy5mci9JTlNpUmVjU2FucyIgPg0KCQkJPG5zMjpDUj4NCgkJCQk8bnMyOkNvZGVDUj4wMDwvbnMyOkNvZGVDUj4NCgkJCQk8bnMyOkxpYmVsbGVDUj5PSzwvbnMyOkxpYmVsbGVDUj4NCgkJCTwvbnMyOkNSPg0KCQkJPG5zMjpJTkRJVklEVT4NCgkJCQk8bnMyOklOU0FDVElGPg0KCQkJCQk8bnMyOklkSW5kaXZpZHU+DQoJCQkJCQk8bnMyOk51bUlkZW50aWZpYW50PjE4MTAzNjMyMjA0NTY8L25zMjpOdW1JZGVudGlmaWFudD4NCgkJCQkJCTxuczI6Q2xlPjc2PC9uczI6Q2xlPg0KCQkJCQk8L25zMjpJZEluZGl2aWR1Pg0KCQkJCQk8bnMyOk9JRD4xLjIuMjUwLjEuMjEzLjEuNC44PC9uczI6T0lEPg0KCQkJCTwvbnMyOklOU0FDVElGPg0KCQkJCTxuczI6SU5TSElTVE8+DQoJCQkJCTxuczI6SWRJbmRpdmlkdT4NCgkJCQkJCTxuczI6TnVtSWRlbnRpZmlhbnQ+MTgxMDM2MzIyMDQ1NjwvbnMyOk51bUlkZW50aWZpYW50Pg0KCQkJCQkJPG5zMjpDbGU+NzY8L25zMjpDbGU+DQoJCQkJCTwvbnMyOklkSW5kaXZpZHU+DQoJCQkJCTxuczI6T0lEPjEuMi4yNTAuMS4yMTMuMS40Ljg8L25zMjpPSUQ+DQoJCQkJPC9uczI6SU5TSElTVE8+DQoJCQkJPG5zMjpJTlNISVNUTz4NCgkJCQkJPG5zMjpJZEluZGl2aWR1Pg0KCQkJCQkJPG5zMjpOdW1JZGVudGlmaWFudD4yODEwMzYzMjIwNDU2PC9uczI6TnVtSWRlbnRpZmlhbnQ+DQoJCQkJCQk8bnMyOkNsZT4yNjwvbnMyOkNsZT4NCgkJCQkJPC9uczI6SWRJbmRpdmlkdT4NCgkJCQkJPG5zMjpPSUQ+MS4yLjI1MC4xLjIxMy4xLjQuODwvbnMyOk9JRD4NCgkJCQk8L25zMjpJTlNISVNUTz4NCgkJCQk8bnMyOlRJUT4NCgkJCQkJPG5zMjpOb21OYWlzc2FuY2U+SEVSTUFOPC9uczI6Tm9tTmFpc3NhbmNlPg0KCQkJCQk8bnMyOkxpc3RlUHJlbm9tPkdBVElFTjwvbnMyOkxpc3RlUHJlbm9tPg0KCQkJCQk8bnMyOlNleGU+TTwvbnMyOlNleGU+DQoJCQkJCTxuczI6RGF0ZU5haXNzYW5jZT4xOTgxLTAzLTI0PC9uczI6RGF0ZU5haXNzYW5jZT4NCgkJCQkJPG5zMjpMaWV1TmFpc3NhbmNlPjYzMjIwPC9uczI6TGlldU5haXNzYW5jZT4NCgkJCQk8L25zMjpUSVE+DQoJCQk8L25zMjpJTkRJVklEVT4NCgkJPC9uczI6UkVTVUxUQVQ+DQoJPC9TOkJvZHk+DQo8L3NvYXA6RW52ZWxvcGU+DQo=',
  };

  final int testCase;
  final String xml;
  final PatientFrInsiResult result;

  const PatientInsiOtherRegimeInjection._(this.testCase, this.xml, this.result);

  String get fileName => 'TEST_2.08_cas$testCase.xml';
  String get fileHash => fileHashes[testCase]!;

  factory PatientInsiOtherRegimeInjection.officialFixture(int testCase) {
    final fixture = _fixtures[testCase];
    if (fixture == null) {
      throw StateError('Choisissez le cas 1 ou 2 du test CNDA 2.08.');
    }
    return PatientInsiOtherRegimeInjection.decode(base64Decode(fixture));
  }

  factory PatientInsiOtherRegimeInjection.decode(List<int> bytes) {
    if (bytes.length > 65536) {
      throw StateError('Le fichier dépasse la taille du XML CNDA attendu.');
    }
    final hash = sha256.convert(bytes).toString();
    int? testCase;
    for (final entry in fileHashes.entries) {
      if (entry.value == hash) {
        testCase = entry.key;
        break;
      }
    }
    if (testCase == null) {
      throw StateError('Le fichier ne correspond pas à un XML officiel du test 2.08.');
    }
    final xml = utf8.decode(bytes);
    final result = const PatientFrInsiResultParser().parseXml(xml);
    if (!result.isSuccess) {
      throw StateError('La réponse CNDA 2.08 ne contient pas le résultat attendu.');
    }
    return PatientInsiOtherRegimeInjection._(testCase, xml, result);
  }

  Map<String, Object?> toEvidence() => {
    'testCase': testCase,
    'source': fileName,
    'sourceHash': fileHash,
    'simulation': true,
    'networkCall': false,
    'requestCreated': false,
    'responseXml': xml,
    'codeCR': '00',
  };
}
