import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xml/xml.dart';
import 'package:abak_desktop_companion/features/patients/models/patient_fr_insi_result.dart';
import 'package:abak_desktop_companion/features/patients/screens/patient_insi_dialogs.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_response_parser.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_ws_ins2_request_builder.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_cr01_injection.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_exchange.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_exchange_transport.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_retrieval_service.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_traits_cr01.dart';

void main() {
  const success = '<RESULTAT><CR><CodeCR>00</CodeCR></CR><INDIVIDU>'
      '<INSACTIF><IdIndividu><NumIdentifiant>1600120020999</NumIdentifiant>'
      '<Cle>28</Cle></IdIndividu><OID>1.2.250.1.213.1.4.8</OID></INSACTIF>'
      '<TIQ><NomNaissance>CORSE</NomNaissance><ListePrenom>JOSEPH</ListePrenom>'
      '<Sexe>M</Sexe><DateNaissance>1960-01-01</DateNaissance>'
      '<LieuNaissance>20020</LieuNaissance></TIQ></INDIVIDU></RESULTAT>';

  for (final mode in PatientInsiTraitsCr01Mode.values) {
    test('ordered WS_INS2 flow and network provenance for $mode', () async {
      final allInjected = mode == PatientInsiTraitsCr01Mode.allResponses;
      final exchanges = <InsiExchange>[];
      var networkCalls = 0;
      final client = MockClient((_) async {
        networkCalls++;
        return http.Response(success, 200);
      });
      try {
        final response = await PatientInsiTraitsCr01.run<PatientFrInsiResult>(
          firstNames: allInjected ? ['PIERRE', 'PAUL', 'JACQUES']
              : ['DOUME', 'JOSEPH', 'PIERRE'],
          mode: mode,
          attempt: (name, injection, variant) {
            final body = const PatientFrInsiWsIns2RequestBuilder().buildBody(
              birthLastName: allInjected ? 'HOUILLES' : 'CORSE',
              firstNames: [name], sexCode: 'M',
              birthDate: allInjected ? '1993-01-27' : '1960-01-01',
            );
            final id = 'attempt-${exchanges.length + 1}';
            final xml = PatientInsiRetrievalService.buildTraitsRequest(
              body, {'professional': '899700870597', 'authorization': 'TEST',
                'version': '1.0.3', 'instance': 'test'},
              '<Assertion xmlns="urn:oasis:names:tc:SAML:2.0:assertion" ID="PS-test"/>',
              DateTime.utc(2026, 12, 9), id,
            );
            return PatientInsiExchangeTransport(client: client).send<PatientFrInsiResult>(
              id: id,
              message: http.Request('POST', Uri.parse(PatientInsiRetrievalService.endpoint))
                ..body = xml,
              injection: injection, requestVariant: variant,
              interpret: (e) => const PatientFrInsiResponseParser()
                  .parseXml(e.responseXml!).result!,
              retainExchange: (e) async => exchanges.add(e),
            );
          },
          isSuccess: (r) => r.isSuccess,
        );
        expect(networkCalls, allInjected ? 0 : 1);
        expect(response.isSuccess, !allInjected);
        final names = exchanges.map((exchange) => XmlDocument.parse(exchange.requestXml)
            .descendants.whereType<XmlElement>()
            .singleWhere((e) => e.name.local == 'Prenom').innerText).toList();
        expect(names, allInjected
            ? ['PIERRE', 'PAUL', 'JACQUES', 'PIERRE PAUL JACQUES']
            : ['DOUME', 'JOSEPH']);
        for (var index = 0; index < exchanges.length; index++) {
          final exchange = exchanges[index];
          final injected = allInjected || index == 0;
          expect(exchange.toMap()['simulation'] == true, injected);
          expect(exchange.requestVariant, contains('${index + 1} — prénom : ${names[index]}'));
          if (injected) {
            expect(exchange.responseXml, PatientInsiCr01Injection.officialFixture().xml);
            expect(exchange.toMap()['networkCall'], isFalse);
          }
        }
        final dir = await Directory.systemTemp.createTemp('insi_traits_cr01_');
        try {
          for (var index = 0; index < exchanges.length; index++) {
            final attemptDir = await Directory('${dir.path}/$index').create();
            final prefix = allInjected ? 'Test_2.07_cas_2' : 'Test_2.07_cas_1';
            await InsiExchange.export(Map<String, dynamic>.from(exchanges[index].toMap()),
                attemptDir.path, prefix);
            final diagnostic = await File('${attemptDir.path}/${prefix}_DIAGNOSTIC.txt').readAsString();
            expect(diagnostic.contains('SIMULATION CNDA'), allInjected || index == 0);
            if (allInjected || index == 0) {
              expect(diagnostic, contains('non transmise'));
            }
          }
        } finally {
          await dir.delete(recursive: true);
        }
      } finally {
        client.close();
      }
    });
  }

  test('normal searches keep their normal transport without simulation labels', () async {
    var count = 0;
    final result = await PatientInsiTraitsCr01.run<bool>(
      firstNames: ['JOSEPH', 'PIERRE'],
      attempt: (name, injection, variant) async {
        count++;
        expect(name, 'JOSEPH');
        expect(injection, isNull);
        expect(variant, isNull);
        return true;
      },
      isSuccess: (r) => r,
    );
    expect(result, isTrue);
    expect(count, 1);
  });

  test('a signing, archive or transport failure aborts the remaining names', () async {
    var count = 0;
    await expectLater(PatientInsiTraitsCr01.run<bool>(
      firstNames: ['DOUME', 'JOSEPH', 'PIERRE'],
      mode: PatientInsiTraitsCr01Mode.firstResponse,
      attempt: (_, injection, _) async {
        count++;
        if (count == 1) return false;
        throw StateError('Technical failure');
      },
      isSuccess: (r) => r,
    ), throwsStateError);
    expect(count, 2);
  });

  test('all planned traits remain validated before CPS or network access', () {
    expect(() => PatientInsiRetrievalService().retrieveWithGivenNames(
      birthLastName: 'CORSE', firstNames: ['DOUME', 'Cœur'], sexCode: 'M',
      birthDate: '1960-01-01', pin: 'unused',
      cr01Mode: PatientInsiTraitsCr01Mode.allResponses,
      retainExchange: (_) async {},
    ), throwsArgumentError);
  });

  testWidgets('PIN confirmation states the chosen scenario and asks for explicit execution', (tester) async {
    final notice = PatientInsiTraitsCr01.notice(PatientInsiTraitsCr01Mode.allResponses);
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: PatientInsiPinDialog(patient: 'TEST CNDA', withVitale: false,
        isFictitiousTest: true, maxTraitAttempts: 4, traitsSimulationNotice: notice),
    )));
    expect(find.text(notice), findsOneWidget);
    expect(find.text('Lancer le scénario CNDA'), findsOneWidget);
    expect(find.textContaining('Cette action authentifie le kiné et transmet'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
