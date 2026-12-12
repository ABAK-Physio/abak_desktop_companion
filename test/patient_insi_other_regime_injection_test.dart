import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abak_desktop_companion/features/patients/models/patient_fr_insi_result.dart';
import 'package:abak_desktop_companion/features/patients/screens/patient_insi_other_regime_injection_dialog.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_result_parser.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_exchange.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_other_regime_injection.dart';

void main() {
  List<Object?> snapshot(PatientFrInsiResult result) => [
    result.insNumber, result.insKey, result.insOid,
    result.birthLastName, result.birthFirstNames, result.birthDate,
    result.sexCode, result.birthPlaceCode,
    result.historicalIns.map((entry) => [entry.insNumber, entry.insKey,
      entry.insOid, entry.startDate, entry.endDate]).toList(),
  ];

  for (final testCase in [1, 2]) {
    final corse = testCase == 1;

    test('official case $testCase keeps exact bytes and all returned identities', () {
      final injection = PatientInsiOtherRegimeInjection.officialFixture(testCase);
      expect(injection.testCase, testCase);
      expect(sha256.convert(utf8.encode(injection.xml)).toString(), corse
          ? 'c4faf1ce6e72502444ae57045600ccee774016ac0065a33309dbc5952c8c3e0c'
          : '980b9ac13ffbf512b80669dff3e06c27bd1a71a05ae77b6ca5c926a4a9131487');
      final result = injection.result;
      expect(result.isSuccess, isTrue);
      expect(result.insNumber, corse ? '180032B020401' : '1810363220456');
      expect(result.insKey, corse ? '23' : '76');
      expect(result.insOid, '1.2.250.1.213.1.4.8');
      expect(result.birthLastName, corse ? 'CORSE' : 'HERMAN');
      expect(result.birthFirstNames, corse ? 'ANTHONY' : 'GATIEN');
      expect(result.birthDate, corse ? '1980-03-02' : '1981-03-24');
      expect(result.birthPlaceCode, corse ? '2B020' : '63220');
      expect(result.historicalIns, hasLength(corse ? 1 : 2));
      // The official files repeat the active INS in their historical list.
      expect(result.historicalIns.first.insNumber, result.insNumber);
      if (!corse) {
        expect(result.historicalIns.last.insNumber, '2810363220456');
        expect(result.historicalIns.last.insKey, '26');
      }
    });

    test('case $testCase parses arbitrary and absent result prefixes identically', () {
      final injection = PatientInsiOtherRegimeInjection.officialFixture(testCase);
      final renamed = injection.xml.replaceAll('ns2:', 'custom:')
          .replaceAll('xmlns:ns2=', 'xmlns:custom=');
      final unprefixed = injection.xml.replaceAll('ns2:', '')
          .replaceAll('xmlns="http://www.cnamts.fr/INSiRecSans"',
              'xmlns="http://www.cnamts.fr/INSiResultat"');
      for (final xml in [renamed, unprefixed]) {
        final result = const PatientFrInsiResultParser().parseXml(xml);
        expect(snapshot(result), snapshot(injection.result));
      }
    });

    testWidgets('case $testCase shows the returned place and identity read only', (tester) async {
      final injection = PatientInsiOtherRegimeInjection.officialFixture(testCase);
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: PatientInsiOtherRegimeInjectionDialog(injection: injection),
      )));
      expect(find.text('Simulation CNDA 2.08 — cas $testCase'), findsOneWidget);
      expect(find.text(corse ? 'CORSE — ANTHONY' : 'HERMAN — GATIEN'), findsOneWidget);
      expect(find.text(corse ? 'Lieu de naissance : 2B020' : 'Lieu de naissance : 63220'), findsOneWidget);
      expect(find.text('Rattacher cette INS au patient'), findsNothing);
      expect(find.text('PIN de la CPS'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('case $testCase exports the exact official XML and honest diagnostic', () async {
      final dir = await Directory.systemTemp.createTemp('insi_other_regime_');
      try {
        final injection = PatientInsiOtherRegimeInjection.officialFixture(testCase);
        final prefix = 'Test_2.08_cas_$testCase';
        final evidence = {...injection.toEvidence(), 'eventId': 'test-event',
          'recordedAt': '2026-12-10T09:00:00Z'};
        await InsiExchange.exportCndaOtherRegime(evidence, dir.path, prefix);
        expect(await File('${dir.path}/${prefix}_REPONSE.xml').readAsBytes(), utf8.encode(injection.xml));
        expect(await File('${dir.path}/${prefix}_REQUETE.xml').exists(), isFalse);
        final diagnostic = await File('${dir.path}/${prefix}_DIAGNOSTIC.txt').readAsString();
        expect(diagnostic, contains(injection.fileName));
        expect(diagnostic, contains('SIMULATION CNDA'));
        expect(diagnostic, contains('Lieu de naissance : ${injection.result.birthPlaceCode}'));
        expect(diagnostic, contains('Aucune requête créée ou émise'));
        await expectLater(InsiExchange.exportCndaOtherRegime(evidence, dir.path, prefix), throwsStateError);
        expect(await File('${dir.path}/${prefix}_REPONSE.xml').readAsBytes(), utf8.encode(injection.xml));
      } finally {
        await dir.delete(recursive: true);
      }
    });
  }

  test('fixture and export reject modified XML, provenance and wrong case', () async {
    final injection = PatientInsiOtherRegimeInjection.officialFixture(1);
    expect(() => PatientInsiOtherRegimeInjection.officialFixture(3), throwsStateError);
    expect(() => PatientInsiOtherRegimeInjection.decode(
        utf8.encode(injection.xml.replaceFirst('2B020', '20020'))), throwsStateError);
    final dir = await Directory.systemTemp.createTemp('insi_other_regime_invalid_');
    try {
      final evidence = injection.toEvidence();
      for (final change in <Map<String, Object?>>[
        {'testCase': 2}, {'simulation': false}, {'networkCall': true},
        {'requestCreated': true}, {'sourceHash': 'other'},
      ]) {
        await expectLater(InsiExchange.exportCndaOtherRegime(
            {...evidence, ...change}, dir.path, 'Test_2.08_cas_1'), throwsStateError);
      }
      await expectLater(InsiExchange.exportCndaOtherRegime(
          Map<String, dynamic>.from(evidence), dir.path, 'Test_2.08_cas_2'), throwsStateError);
      expect(await dir.list().toList(), isEmpty);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
