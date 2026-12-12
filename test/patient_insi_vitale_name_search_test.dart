import 'dart:convert';
import 'dart:io';

import 'package:abak_vitale/abak_vitale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xml/xml.dart';
import 'package:abak_desktop_companion/features/patients/screens/patient_insi_dialogs.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_response_parser.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_cr01_injection.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_exchange.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_exchange_transport.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_retrieval_service.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_vitale_name_search.dart';
import 'package:abak_desktop_companion/features/patients/models/patient_fr_insi_result.dart';

void main() {
  VitaleIdentity card({String? used = 'NESSI', String? birth = 'NESSI'}) =>
      VitaleIdentity(
        lastName: used, insuredBirthLastName: birth, firstName: 'TEST',
        nir: '1870601000001', birthOrder: 1, birthDateRaw: '26061987',
        cardSerial: '123456789',
      );

  test('the built-in CR01 is byte-for-byte identical to the official fixture', () async {
    final original = base64Decode((await File('test/fixtures/insi_rep_cr01.b64')
        .readAsString()).trim());
    final injection = PatientInsiCr01Injection.officialFixture();
    expect(utf8.encode(injection.xml), original);
    expect(injection.result.isNotFound, isTrue);
  });

  test('identical, different and absent used names produce bounded search plans', () {
    expect(PatientInsiVitaleNameSearch.plan(card()), ['NESSI']);
    expect(PatientInsiVitaleNameSearch.plan(card(used: 'DE VINCI')), ['NESSI', 'DE VINCI']);
    expect(PatientInsiVitaleNameSearch.plan(card(used: null)), ['NESSI']);
    expect(PatientInsiVitaleNameSearch.plan(card(used: '  nessi  ')), ['NESSI']);
    expect(PatientInsiVitaleNameSearch.plan(card(birth: null)), [null]);
    expect(PatientInsiVitaleNameSearch.plan(card(birth: null, used: null)), [null]);
  });

  for (final scenario in <String, List<String>>{
    'Lionel': ['NESSI'],
    'Leonard': ['NESSI', 'DE VINCI'],
    'Damien': ['NESSI'],
  }.entries) {
    test('CR01 simulation for ${scenario.key} retains the expected requests without HTTP', () async {
      final selected = card(used: scenario.key == 'Leonard'
          ? 'DE VINCI' : scenario.key == 'Damien' ? null : 'NESSI');
      final exchanges = <InsiExchange>[];
      var networkCalls = 0;
      final client = MockClient((_) async {
        networkCalls++;
        throw StateError('A simulation must never send HTTP');
      });
      try {
        final response = await PatientInsiVitaleNameSearch.run<PatientFrInsiResult>(
          card: selected,
          attempt: (name, number) async {
            final xml = PatientInsiRetrievalService.buildRequest(
              selected,
              {'professional': '899700870597', 'billing': '2007070592',
                'authorization': 'TEST', 'version': '1.0.3', 'instance': 'test'},
              '<Assertion xmlns="urn:oasis:names:tc:SAML:2.0:assertion" ID="PS-test"/>',
              DateTime.utc(2026, 12, 9), 'attempt-$number',
              requestBirthLastName: name,
            );
            return PatientInsiExchangeTransport(client: client).send<PatientFrInsiResult>(
              id: 'attempt-$number',
              message: http.Request('POST', Uri.parse(PatientInsiRetrievalService.endpoint))
                ..body = xml,
              injection: PatientInsiCr01Injection.officialFixture(),
              requestVariant: '$number: $name',
              interpret: (e) => const PatientFrInsiResponseParser()
                  .parseXml(e.responseXml!).result!,
              retainExchange: (e) async => exchanges.add(e),
            );
          },
          isSuccess: (r) => r.isSuccess,
        );
        expect(response.isNotFound, isTrue);
        expect(networkCalls, 0);
        expect(exchanges.length, scenario.value.length);
        final actualNames = <String>[];
        for (final e in exchanges) {
          final document = XmlDocument.parse(e.requestXml);
          actualNames.add(document.descendants.whereType<XmlElement>()
              .singleWhere((n) => n.name.local == 'NomNaissance').innerText);
          expect(e.toMap()['simulation'], isTrue);
          expect(e.toMap()['networkCall'], isFalse);
          expect(e.toMap()['sourceHash'], PatientInsiCr01Injection.fileHash);
          expect(e.httpStatus, 200);
          expect(e.failure, isNull);
        }
        expect(actualNames, scenario.value);
        if (exchanges.length == 2) {
          String surnameOnlyRemoved(String xml) {
            final document = XmlDocument.parse(xml);
            final surname = document.descendants.whereType<XmlElement>()
                .singleWhere((e) => e.name.local == 'NomNaissance');
            surname.children..clear()..add(XmlText('NAME'));
            // Message and assertion UUIDs legitimately differ between requests.
            final body = document.descendants.whereType<XmlElement>()
                .singleWhere((e) => e.name.local == 'RECVITALE');
            return body.toXmlString();
          }
          expect(surnameOnlyRemoved(exchanges[0].requestXml),
              surnameOnlyRemoved(exchanges[1].requestXml));
        }
      } finally {
        client.close();
      }
    });
  }

  test('a unique identity stops before the used-name attempt', () async {
    final names = <String?>[];
    final result = await PatientInsiVitaleNameSearch.run<String>(
      card: card(used: 'DE VINCI'),
      attempt: (name, _) async { names.add(name); return '00'; },
      isSuccess: (r) => r == '00',
    );
    expect(result, '00');
    expect(names, ['NESSI']);
  });

  test('a technical failure stops without a second request', () async {
    var attempts = 0;
    await expectLater(PatientInsiVitaleNameSearch.run<String>(
      card: card(used: 'DE VINCI'),
      attempt: (_, _) async { attempts++; throw StateError('SOAP fault'); },
      isSuccess: (_) => false,
    ), throwsStateError);
    expect(attempts, 1);
  });

  test('invalid card names fail before any attempt', () async {
    var attempts = 0;
    await expectLater(PatientInsiVitaleNameSearch.run<String>(
      card: card(used: 'INVALID2'),
      attempt: (_, _) async { attempts++; return '01'; },
      isSuccess: (_) => false,
    ), throwsStateError);
    expect(attempts, 0);
  });

  test('simulation exports include the request, exact response and explicit origin', () async {
    final directory = await Directory.systemTemp.createTemp('insi-name-simulation-');
    try {
      final injection = PatientInsiCr01Injection.officialFixture();
      final evidence = InsiExchange(
        id: 'simulated', requestXml: '<request/>', responseXml: injection.xml,
        httpStatus: 200, recordedAt: DateTime.utc(2026, 12, 9),
        simulationSourceHash: PatientInsiCr01Injection.fileHash,
        requestVariant: '1 — nom patronymique : NESSI',
      ).toMap();
      await InsiExchange.export(Map<String, dynamic>.from(evidence),
          directory.path, 'Test_1.07_cas_1');
      expect(await File('${directory.path}/Test_1.07_cas_1_REQUETE.xml').readAsString(), '<request/>');
      expect(await File('${directory.path}/Test_1.07_cas_1_REPONSE.xml').readAsString(), injection.xml);
      final diagnostic = await File('${directory.path}/Test_1.07_cas_1_DIAGNOSTIC.txt').readAsString();
      expect(diagnostic, contains('SIMULATION CNDA'));
      expect(diagnostic, contains('Aucun appel réseau'));
      expect(diagnostic, contains('HTTP : 200 (simulé)'));
      expect(diagnostic, contains('nom patronymique : NESSI'));
      final invalid = Map<String, dynamic>.from(evidence)..['sourceHash'] = 'wrong';
      await expectLater(InsiExchange.export(invalid, directory.path,
          'Test_1.07_cas_2'), throwsStateError);
      expect(await File('${directory.path}/Test_1.07_cas_2_REQUETE.xml').exists(), isFalse);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  testWidgets('the CPS confirmation states the simulated response and two-step plan', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: PatientInsiPinDialog(
        patient: 'DE VINCI LEONARD', isFictitiousTest: true,
        simulateCr01: true, vitaleNames: ['NESSI', 'DE VINCI'],
      ),
    )));
    expect(find.textContaining('Simulation CNDA 1.07'), findsOneWidget);
    expect(find.textContaining('deux recherches maximum'), findsOneWidget);
    final send = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Simuler la recherche'));
    expect(send.onPressed, isNull);
    expect(find.text('Interroger INSi'), findsNothing);
  });
}
