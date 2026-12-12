import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abak_desktop_companion/features/patients/screens/patient_insi_nia_injection_dialog.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_exchange.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_nia_injection.dart';

void main() {
  test('official fixture keeps its exact bytes and NIA identity', () {
    final injection = PatientInsiNiaInjection.officialFixture();
    expect(sha256.convert(utf8.encode(injection.xml)).toString(),
        'ff374a4383d764afa2e7a6bab75e2a9fe74234cb57c7e4798ed9d44641ee4b4a');
    final result = injection.result;
    expect(result.isSuccess, isTrue);
    expect(result.insNumber, '1090763220888');
    expect(result.insKey, '35');
    expect(result.insOid, '1.2.250.1.213.1.4.9');
    expect(result.birthLastName, 'PROVISOIRE');
    expect(result.birthFirstNames, 'MATRICULE');
    expect(result.birthDate, '2009-07-01');
    expect(result.sexCode, 'M');
    expect(result.historicalIns, isEmpty);
    expect(injection.toEvidence()['networkCall'], isFalse);
  });

  test('rejects altered XML rather than changing the NIA into a NIR', () {
    final xml = PatientInsiNiaInjection.officialFixture().xml;
    expect(() => PatientInsiNiaInjection.decode(utf8.encode(
        xml.replaceFirst('1.2.250.1.213.1.4.9', '1.2.250.1.213.1.4.8'))), throwsStateError);
  });

  testWidgets('the shared notice identifies NIA OIDs and remains absent for a NIR', (tester) async {
    for (final oid in ['1.2.250.1.213.1.4.9', '1.2.250.1.213.1.4.11']) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: PatientInsiNiaNotice(oid: oid),
      )));
      expect(find.text('Matricule NIA : identifiant non définitif.'), findsOneWidget);
    }
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: PatientInsiNiaNotice(oid: '1.2.250.1.213.1.4.8'),
    )));
    expect(find.textContaining('non définitif'), findsNothing);
  });

  testWidgets('the injected result shows the non definitive status without an apply action', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: PatientInsiNiaInjectionDialog(injection: PatientInsiNiaInjection.officialFixture()),
    )));
    expect(find.text('Simulation CNDA 2.05 — NIA retourné'), findsOneWidget);
    expect(find.text('PROVISOIRE — MATRICULE'), findsOneWidget);
    expect(find.textContaining('1090763220888 — clé 35'), findsOneWidget);
    expect(find.text('Matricule NIA : identifiant non définitif.'), findsOneWidget);
    expect(find.text('Rattacher cette INS au patient'), findsNothing);
    expect(find.text('PIN de la CPS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('exports exact response and clear simulation evidence without a request', () async {
    final dir = await Directory.systemTemp.createTemp('insi_nia_');
    try {
      final injection = PatientInsiNiaInjection.officialFixture();
      await InsiExchange.exportCndaNia({
        ...injection.toEvidence(), 'eventId': 'test-event',
        'recordedAt': '2026-12-09T15:00:00Z',
      }, dir.path, 'Test_2.05_cas_1');
      expect(await File('${dir.path}/Test_2.05_cas_1_REPONSE.xml').readAsBytes(),
          utf8.encode(injection.xml));
      expect(await File('${dir.path}/Test_2.05_cas_1_REQUETE.xml').exists(), isFalse);
      final diagnostic = await File('${dir.path}/Test_2.05_cas_1_DIAGNOSTIC.txt').readAsString();
      expect(diagnostic, contains('SIMULATION CNDA'));
      expect(diagnostic, contains('Identifiant non définitif'));
      expect(diagnostic, contains('Aucune requête créée ou émise'));
      expect(diagnostic, contains('Aucun statut HTTP reçu'));
      await expectLater(InsiExchange.exportCndaNia(
          Map<String, dynamic>.from(injection.toEvidence()), dir.path,
          'Test_2.05_cas_1'), throwsStateError);
      expect(await File('${dir.path}/Test_2.05_cas_1_REPONSE.xml').readAsBytes(),
          utf8.encode(injection.xml));
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('export rejects inconsistent provenance or classification', () async {
    final dir = await Directory.systemTemp.createTemp('insi_nia_invalid_');
    try {
      final evidence = PatientInsiNiaInjection.officialFixture().toEvidence();
      for (final change in <Map<String, Object?>>[
        {'networkCall': true}, {'simulation': false}, {'requestCreated': true},
        {'sourceHash': 'other'}, {'responseXml': '<RESULTAT />'},
      ]) {
        await expectLater(InsiExchange.exportCndaNia(
            {...evidence, ...change}, dir.path, 'Test_2.05_cas_1'), throwsStateError);
      }
      await expectLater(InsiExchange.exportCndaNia(
          Map<String, dynamic>.from(evidence), dir.path,
          'Test_2.04_cas_2'), throwsStateError);
      expect(await dir.list().toList(), isEmpty);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
