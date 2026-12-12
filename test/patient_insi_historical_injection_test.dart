import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:abak_desktop_companion/features/patients/screens/patient_insi_historical_injection_dialog.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_result_parser.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_exchange.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_historical_injection.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_nia_injection.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_other_regime_injection.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_qualification_service.dart';

void main() {
  test('official fixture keeps its exact bytes and both historical identifiers', () {
    final injection = PatientInsiHistoricalInjection.officialFixture();
    expect(sha256.convert(utf8.encode(injection.xml)).toString(),
        '38adaa5ce653126c392f74d5e9438eb60caaa58ab0fcdbece22a028dcbe3ea5f');
    final result = injection.result;
    expect(result.insNumber, '1090763220834');
    expect(result.insKey, '89');
    expect(result.birthLastName, 'ECETINSI');
    expect(result.birthFirstNames, 'PIERRE-ALAIN MURIEL FLORIANT');
    expect(result.historicalIns.map((entry) => entry.insNumber),
        ['2090763220834', '2090663220123']);
    expect(result.historicalIns.map((entry) => entry.insKey), ['39', '55']);
    for (final entry in result.historicalIns) {
      expect(entry.insOid, '1.2.250.1.213.1.4.8');
      expect(entry.startDate, isNull);
      expect(entry.endDate, isNull);
    }
  });

  test('rejects altered official XML', () {
    final xml = PatientInsiHistoricalInjection.officialFixture().xml;
    expect(() => PatientInsiHistoricalInjection.decode(
        utf8.encode(xml.replaceFirst('ECETINSI', 'AUTRE'))), throwsStateError);
  });

  test('the common parser retains ten historical changes without truncation', () {
    final xml = PatientInsiHistoricalInjection.officialFixture().xml;
    final historical = RegExp(r'<ns2:INSHISTO>[\s\S]*?</ns2:INSHISTO>');
    final first = historical.firstMatch(xml)!.group(0)!;
    final ten = List.generate(10, (i) => first.replaceFirst(
        '2090763220834', '20907632208${i + 10}')).join();
    final expanded = xml.replaceAll(historical, '')
        .replaceFirst('<ns2:TIQ>', '$ten<ns2:TIQ>');
    final result = const PatientFrInsiResultParser().parseXml(expanded);
    expect(result.insNumber, '1090763220834');
    expect(result.historicalIns, hasLength(10));
    expect(result.historicalIns.last.insNumber, '2090763220819');
  });

  test('exports exact response and explicit simulation diagnostic without request', () async {
    final dir = await Directory.systemTemp.createTemp('insi_history_');
    try {
      final injection = PatientInsiHistoricalInjection.officialFixture();
      await InsiExchange.exportCndaHistorical({
        ...injection.toEvidence(), 'eventId': 'test-event',
        'recordedAt': '2026-12-09T15:00:00Z',
      }, dir.path, 'Test_2.04_cas_2');
      expect(await File('${dir.path}/Test_2.04_cas_2_REPONSE.xml').readAsBytes(),
          utf8.encode(injection.xml));
      expect(await File('${dir.path}/Test_2.04_cas_2_REQUETE.xml').exists(), isFalse);
      final diagnostic = await File('${dir.path}/Test_2.04_cas_2_DIAGNOSTIC.txt').readAsString();
      expect(diagnostic, contains('SIMULATION CNDA'));
      expect(diagnostic, contains('2 INS historisées'));
      expect(diagnostic, contains('Aucune requête créée ou émise'));
      expect(diagnostic, contains('Aucun statut HTTP reçu'));
      await expectLater(InsiExchange.exportCndaHistorical(
          Map<String, dynamic>.from(injection.toEvidence()), dir.path,
          'Test_2.04_cas_2'), throwsStateError);
      expect(await File('${dir.path}/Test_2.04_cas_2_REPONSE.xml').readAsBytes(),
          utf8.encode(injection.xml));
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('export rejects inconsistent provenance or classification', () async {
    final dir = await Directory.systemTemp.createTemp('insi_history_invalid_');
    try {
      final evidence = PatientInsiHistoricalInjection.officialFixture().toEvidence();
      for (final change in <Map<String, Object?>>[
        {'networkCall': true}, {'simulation': false}, {'requestCreated': true},
        {'sourceHash': 'other'}, {'responseXml': '<RESULTAT />'},
      ]) {
        await expectLater(InsiExchange.exportCndaHistorical(
            {...evidence, ...change}, dir.path, 'Test_2.04_cas_2'), throwsStateError);
      }
      await expectLater(InsiExchange.exportCndaHistorical(
          Map<String, dynamic>.from(evidence), dir.path,
          'Test_2.04_cas_1'), throwsStateError);
      expect(await dir.list().toList(), isEmpty);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  testWidgets('simulation result exposes both historical INS and only a close action', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: PatientInsiHistoricalInjectionDialog(
        injection: PatientInsiHistoricalInjection.officialFixture(),
      ),
    )));
    expect(find.text('Simulation CNDA 2.04 — cas 2'), findsOneWidget);
    expect(find.text('INS historisées : 2'), findsOneWidget);
    expect(find.textContaining('2090763220834 — clé 39'), findsOneWidget);
    expect(find.textContaining('2090663220123 — clé 55'), findsOneWidget);
    expect(find.text('Fermer'), findsOneWidget);
    expect(find.text('Rattacher cette INS au patient'), findsNothing);
    expect(find.text('PIN de la CPS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('local evidence retention', () {
    late Database db;
    late PatientQualificationService service;

    setUp(() async {
      sqfliteFfiInit();
      db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await db.execute('CREATE TABLE patients (patient_id TEXT PRIMARY KEY)');
      await db.execute('CREATE TABLE patient_fr_health_identity ('
          'patient_id TEXT PRIMARY KEY, identity_fictitious INTEGER, '
          'identity_doubtful INTEGER, identity_status TEXT)');
      await db.execute('CREATE TABLE patient_vitale_readings (patient_id TEXT, read_at INTEGER)');
      await db.execute('CREATE TABLE practitioners (is_active INTEGER, archived_at INTEGER, display_name TEXT)');
      await db.execute('CREATE TABLE patient_identity_events ('
          'event_id TEXT PRIMARY KEY, patient_id TEXT, occurred_at INTEGER, '
          'event_kind TEXT, before_json TEXT, after_json TEXT)');
      await db.insert('patients', {'patient_id': 'patient'});
      await db.insert('patient_fr_health_identity', {
        'patient_id': 'patient', 'identity_fictitious': 1,
        'identity_doubtful': 0, 'identity_status': 'provisional',
      });
      service = PatientQualificationService(database: () async => db);
    });

    tearDown(() async => db.close());

    test('archives XML without altering identity and cannot apply simulation as a real response', () async {
      final before = await db.query('patient_fr_health_identity');
      await service.retainCndaHistoricalInjection(
          'patient', PatientInsiHistoricalInjection.officialFixture());
      expect(await db.query('patient_fr_health_identity'), before);
      final event = (await db.query('patient_identity_events')).single;
      expect(event['event_kind'], 'cnda_insi_historical_injection');
      final evidence = jsonDecode(event['after_json'] as String) as Map;
      expect(evidence['simulation'], isTrue);
      expect(evidence['networkCall'], isFalse);
      expect(evidence['requestCreated'], isFalse);
      expect(evidence['responseXml'], PatientInsiHistoricalInjection.officialFixture().xml);
      await expectLater(service.applyInsiResponse('patient', event['event_id'] as String), throwsStateError);
      expect(await db.query('patient_fr_health_identity'), before);
    });

    test('refuses real and doubtful patient records', () async {
      for (final flags in [
        {'identity_fictitious': 0, 'identity_doubtful': 0},
        {'identity_fictitious': 1, 'identity_doubtful': 1},
      ]) {
        await db.update('patient_fr_health_identity', flags);
        await expectLater(service.retainCndaHistoricalInjection(
            'patient', PatientInsiHistoricalInjection.officialFixture()), throwsStateError);
        await expectLater(service.retainCndaNiaInjection(
            'patient', PatientInsiNiaInjection.officialFixture()), throwsStateError);
        await expectLater(service.retainCndaOtherRegimeInjection(
            'patient', PatientInsiOtherRegimeInjection.officialFixture(1)), throwsStateError);
      }
      expect(await db.query('patient_identity_events'), isEmpty);
    });

    test('archives NIA simulation without modifying or qualifying the identity', () async {
      final before = await db.query('patient_fr_health_identity');
      await service.retainCndaNiaInjection(
          'patient', PatientInsiNiaInjection.officialFixture());
      expect(await db.query('patient_fr_health_identity'), before);
      final event = (await db.query('patient_identity_events')).single;
      expect(event['event_kind'], 'cnda_insi_nia_injection');
      final evidence = jsonDecode(event['after_json'] as String) as Map;
      expect(evidence['simulation'], isTrue);
      expect(evidence['networkCall'], isFalse);
      expect(evidence['requestCreated'], isFalse);
      expect(evidence['responseXml'], PatientInsiNiaInjection.officialFixture().xml);
      await expectLater(service.applyInsiResponse('patient', event['event_id'] as String), throwsStateError);
      expect(await db.query('patient_fr_health_identity'), before);
    });

    for (final testCase in [1, 2]) {
      test('archives test 2.08 case $testCase without changing the identity', () async {
        final before = await db.query('patient_fr_health_identity');
        final injection = PatientInsiOtherRegimeInjection.officialFixture(testCase);
        await service.retainCndaOtherRegimeInjection('patient', injection);
        expect(await db.query('patient_fr_health_identity'), before);
        final event = (await db.query('patient_identity_events')).single;
        expect(event['event_kind'], 'cnda_insi_other_regime_injection');
        final evidence = jsonDecode(event['after_json'] as String) as Map;
        expect(evidence['testCase'], testCase);
        expect(evidence['source'], injection.fileName);
        expect(evidence['networkCall'], isFalse);
        expect(evidence['requestCreated'], isFalse);
        expect(evidence['responseXml'], injection.xml);
        await expectLater(service.applyInsiResponse('patient', event['event_id'] as String), throwsStateError);
        expect(await db.query('patient_fr_health_identity'), before);
      });
    }
  });
}
