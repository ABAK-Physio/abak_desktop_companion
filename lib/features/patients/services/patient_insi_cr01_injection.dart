import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/patient_fr_insi_result.dart';
import 'patient_fr_insi_response_parser.dart';

/// Offline CNDA response. Contains no transport or identity update operation.
class PatientInsiCr01Injection {
  PatientInsiCr01Injection._(this.xml, this.result);

  static const fileHash =
      'f7ee47f0e24cfd5971febdf5dc3332bfe334a690566a76d4c1352ae9e6970456';
  final String xml;
  final PatientFrInsiResult result;

  /// Exact REP_CR01.xml bytes from the user-supplied CNDA package 05.00.00.
  /// The same pinned SHA-256 as imported responses is checked before use.
  static PatientInsiCr01Injection officialFixture() => decode(base64Decode(
      'PD94bWwgdmVyc2lvbj0iMS4wIiBlbmNvZGluZz0iVVRGLTgiPz4NCjxzb2FwOkVudmVsb3BlIHht'
      'bG5zOnNvYXA9Imh0dHA6Ly93d3cudzMub3JnLzIwMDMvMDUvc29hcC1lbnZlbG9wZSI+DQogIDxT'
      'OkJvZHkgeG1sbnM6Uz0iaHR0cDovL3d3dy53My5vcmcvMjAwMy8wNS9zb2FwLWVudmVsb3BlIj4N'
      'CiAgICA8UkVTVUxUQVQgeG1sbnM6bnMzPSJodHRwOi8vd3d3LmNuYW10cy5mci9JTlNpUmVjVml0'
      'IiB4bWxuczpuczI9Imh0dHA6Ly93d3cuY25hbXRzLmZyL0lOU2lSZWNTYW5zIiB4bWxucz0iaHR0'
      'cDovL3d3dy5jbmFtdHMuZnIvSU5TaVJlc3VsdGF0Ij4NCiAgICAgIDxDUj4NCiAgICAgICAgPENv'
      'ZGVDUj4wMTwvQ29kZUNSPg0KICAgICAgICA8TGliZWxsZUNSPkF1Y3VuZSBpZGVudGl0ZSB0cm91'
      'dmVlPC9MaWJlbGxlQ1I+DQogICAgICA8L0NSPg0KICAgIDwvUkVTVUxUQVQ+DQogIDwvUzpCb2R5'
      'Pg0KPC9zb2FwOkVudmVsb3BlPg==',
  ));

  static PatientInsiCr01Injection decode(List<int> bytes) {
    if (bytes.length > 65536 || sha256.convert(bytes).toString() != fileHash) {
      throw StateError('Choisissez REP_CR01.xml original du package CNDA INSi 05.00.00.');
    }
    final xml = utf8.decode(bytes);
    final response = const PatientFrInsiResponseParser().parseXml(xml);
    if (response.isFault || response.result?.isNotFound != true) {
      throw StateError('La réponse injectée ne correspond pas au CR 01 attendu.');
    }
    return PatientInsiCr01Injection._(xml, response.result!);
  }
}
