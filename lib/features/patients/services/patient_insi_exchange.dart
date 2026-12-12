import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'patient_insi_cr01_injection.dart';
import 'patient_insi_historical_injection.dart';
import 'patient_insi_nia_injection.dart';
import 'patient_insi_other_regime_injection.dart';

/// Technical evidence only. Never stores the CPS PIN or private key.
class InsiExchange {
  const InsiExchange({
    required this.id,
    required this.requestXml,
    required this.recordedAt,
    this.responseXml,
    this.httpStatus,
    this.failure,
    this.simulationSourceHash,
    this.requestVariant,
  });

  final String id, requestXml;
  final String? responseXml, failure;
  final int? httpStatus;
  final DateTime recordedAt;
  final String? simulationSourceHash, requestVariant;

  static String digest(String text) => sha256.convert(utf8.encode(text)).toString();

  Map<String, Object?> toMap() => {
    'requestId': id,
    'requestXml': requestXml,
    'requestHash': digest(requestXml),
    'responseXml': responseXml,
    'responseHash': responseXml == null ? null : digest(responseXml!),
    'httpStatus': httpStatus,
    'failure': failure,
    'recordedAt': recordedAt.toIso8601String(),
    if (requestVariant != null) 'requestVariant': requestVariant,
    if (simulationSourceHash != null) ...{
      'simulation': true,
      'networkCall': false,
      'sourceHash': simulationSourceHash,
    },
  };

  static Future<void> export(
    Map<String, dynamic> evidence,
    String directory,
    String prefix,
  ) async {
    if (!RegExp(r'^Test_[1-4]\.[0-9]{2}(_cas_[1-9][0-9]*)?$').hasMatch(prefix)) {
      throw StateError('Numéro de test ou de cas invalide.');
    }
    final request = evidence['requestXml'] as String?;
    final response = evidence['responseXml'] as String?;
    if (request == null || digest(request) != evidence['requestHash'] ||
        (response != null && digest(response) != evidence['responseHash'])) {
      throw StateError('Les traces conservées sont incomplètes ou incohérentes.');
    }
    final simulated = evidence['simulation'] == true;
    if (simulated) {
      if (evidence['networkCall'] != false ||
          evidence['sourceHash'] != PatientInsiCr01Injection.fileHash ||
          response == null) {
        throw StateError('Origine de la réponse simulée incohérente.');
      }
      PatientInsiCr01Injection.decode(utf8.encode(response));
    }
    final files = <String, String>{
      '${prefix}_REQUETE.xml': request,
      '${prefix}_REPONSE.xml': ?response,
      '${prefix}_DIAGNOSTIC.txt':
          '${simulated ? 'SIMULATION CNDA — REP_CR01.xml\nRequête construite et signée, non transmise. Aucun appel réseau.\n' : ''}'
          '${evidence['requestVariant'] == null ? '' : 'Étape : ${evidence['requestVariant']}\n'}'
          'Échange : ${evidence['requestId']}\n'
          'Date UTC : ${evidence['recordedAt']}\n'
          'HTTP : ${evidence['httpStatus'] ?? 'non reçu'}${simulated ? ' (simulé)' : ''}\n'
          'Réponse : ${response == null ? 'aucune réponse complète conservée' : 'conservée'}\n'
          'Diagnostic : ${evidence['failure'] ?? 'traitement terminé'}\n',
    };
    await _writeFiles(directory, files);
  }

  static Future<void> exportCndaCr01(
    Map<String, dynamic> evidence,
    String directory,
    String prefix,
  ) async {
    if (!RegExp(r'^Test_[1-4]\.[0-9]{2}(_cas_[1-9][0-9]*)?$').hasMatch(prefix)) {
      throw StateError('Numéro de test ou de cas invalide.');
    }
    if (evidence['simulation'] != true || evidence['networkCall'] != false ||
        evidence['sourceHash'] != PatientInsiCr01Injection.fileHash ||
        evidence['responseXml'] is! String) {
      throw StateError('La preuve de simulation CNDA est incohérente.');
    }
    final injection = PatientInsiCr01Injection.decode(
      utf8.encode(evidence['responseXml'] as String),
    );
    await _writeFiles(directory, {
      '${prefix}_REPONSE.xml': injection.xml,
      '${prefix}_DIAGNOSTIC.txt':
          'SIMULATION CNDA — REP_CR01.xml — package INSi 05.00.00\n'
          'Événement : ${evidence['eventId']}\n'
          'Date UTC : ${evidence['recordedAt']}\n'
          'CodeCR : 01 — aucune identité trouvée.\n'
          'Aucun appel réseau. Aucune requête émise.\n'
          'Identité du patient inchangée.\n'
          'Cette simulation seule ne valide pas un scénario CNDA complet.\n'
          'SHA-256 du XML officiel : ${PatientInsiCr01Injection.fileHash}\n',
    });
  }

  static Future<void> exportCndaHistorical(
    Map<String, dynamic> evidence,
    String directory,
    String prefix,
  ) async {
    if (prefix != 'Test_2.04_cas_2') {
      throw StateError('Utilisez le numéro de test 2.04 et le cas 2 pour cette injection.');
    }
    if (evidence['simulation'] != true || evidence['networkCall'] != false ||
        evidence['requestCreated'] != false ||
        evidence['source'] != PatientInsiHistoricalInjection.fileName ||
        evidence['sourceHash'] != PatientInsiHistoricalInjection.fileHash ||
        evidence['responseXml'] is! String) {
      throw StateError('La preuve de simulation CNDA 2.04 est incohérente.');
    }
    final injection = PatientInsiHistoricalInjection.decode(
      utf8.encode(evidence['responseXml'] as String),
    );
    await _writeFiles(directory, {
      '${prefix}_REPONSE.xml': injection.xml,
      '${prefix}_DIAGNOSTIC.txt':
          'SIMULATION CNDA — TEST_2.04_cas2.xml — package INSi 05.00.00\n'
          'Événement : ${evidence['eventId']}\n'
          'Date UTC : ${evidence['recordedAt']}\n'
          'CodeCR : 00 — INS actif et ${injection.result.historicalIns.length} INS historisées.\n'
          'Injection locale du fichier officiel. Aucun appel réseau ni utilisation de CPS.\n'
          'Aucune requête créée ou émise. Aucun statut HTTP reçu.\n'
          'Identité du patient inchangée ; aucun rattachement ni qualification.\n'
          'SHA-256 du XML officiel : ${PatientInsiHistoricalInjection.fileHash}\n',
    });
  }

  static Future<void> exportCndaNia(
    Map<String, dynamic> evidence,
    String directory,
    String prefix,
  ) async {
    if (prefix != 'Test_2.05_cas_1') {
      throw StateError('Utilisez le numéro de test 2.05 et le cas 1 pour cette injection.');
    }
    if (evidence['simulation'] != true || evidence['networkCall'] != false ||
        evidence['requestCreated'] != false ||
        evidence['source'] != PatientInsiNiaInjection.fileName ||
        evidence['sourceHash'] != PatientInsiNiaInjection.fileHash ||
        evidence['responseXml'] is! String) {
      throw StateError('La preuve de simulation CNDA 2.05 est incohérente.');
    }
    final injection = PatientInsiNiaInjection.decode(
      utf8.encode(evidence['responseXml'] as String),
    );
    await _writeFiles(directory, {
      '${prefix}_REPONSE.xml': injection.xml,
      '${prefix}_DIAGNOSTIC.txt':
          'SIMULATION CNDA — TEST_2.05.xml — package INSi 05.00.00\n'
          'Événement : ${evidence['eventId']}\n'
          'Date UTC : ${evidence['recordedAt']}\n'
          'CodeCR : 00 — NIA ${injection.result.insNumber}, clé ${injection.result.insKey}.\n'
          'OID : ${injection.result.insOid}. Identifiant non définitif.\n'
          'Injection locale du fichier officiel. Aucun appel réseau ni utilisation de CPS.\n'
          'Aucune requête créée ou émise. Aucun statut HTTP reçu.\n'
          'Identité du patient inchangée ; aucun rattachement ni qualification.\n'
          'SHA-256 du XML officiel : ${PatientInsiNiaInjection.fileHash}\n',
    });
  }

  static Future<void> exportCndaOtherRegime(
    Map<String, dynamic> evidence,
    String directory,
    String prefix,
  ) async {
    if (evidence['simulation'] != true || evidence['networkCall'] != false ||
        evidence['requestCreated'] != false || evidence['responseXml'] is! String) {
      throw StateError('La preuve de simulation CNDA 2.08 est incohérente.');
    }
    final injection = PatientInsiOtherRegimeInjection.decode(
      utf8.encode(evidence['responseXml'] as String),
    );
    if (evidence['testCase'] != injection.testCase ||
        evidence['source'] != injection.fileName ||
        evidence['sourceHash'] != injection.fileHash) {
      throw StateError('L’origine ou le cas du fichier CNDA 2.08 est incohérent.');
    }
    if (prefix != 'Test_2.08_cas_${injection.testCase}') {
      throw StateError('Utilisez le numéro de test 2.08 et le cas ${injection.testCase} pour cette injection.');
    }
    await _writeFiles(directory, {
      '${prefix}_REPONSE.xml': injection.xml,
      '${prefix}_DIAGNOSTIC.txt':
          'SIMULATION CNDA — ${injection.fileName} — package INSi 05.00.00\n'
          'Événement : ${evidence['eventId']}\n'
          'Date UTC : ${evidence['recordedAt']}\n'
          'CodeCR : 00 — INS ${injection.result.insNumber}, clé ${injection.result.insKey}.\n'
          'Lieu de naissance : ${injection.result.birthPlaceCode}.\n'
          'Injection locale du fichier officiel. Aucun appel réseau ni utilisation de CPS.\n'
          'Aucune requête créée ou émise. Aucun statut HTTP reçu.\n'
          'Identité du patient inchangée ; aucun rattachement ni qualification.\n'
          'SHA-256 du XML officiel : ${injection.fileHash}\n',
    });
  }

  static Future<void> _writeFiles(
    String directory,
    Map<String, String> files,
  ) async {
    final root = Directory(directory);
    final created = <File>[];
    try {
      for (final entry in files.entries) {
        final file = File.fromUri(root.uri.resolve(entry.key));
        await file.create(exclusive: true);
        created.add(file);
        await file.writeAsString(entry.value, encoding: utf8, flush: true);
      }
    } catch (_) {
      for (final file in created.reversed) {
        try { await file.delete(); } catch (_) { /* Do not mask export failure. */ }
      }
      throw StateError(
        'Export non terminé : vérifiez les droits du dossier et utilisez un nom de test/cas encore disponible. Aucun fichier existant n’a été remplacé.',
      );
    }
  }
}
