import 'package:abak_desktop_companion/features/patients/screens/patient_insi_dialogs.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_response_parser.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_ws_ins2_request_builder.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_cr01_injection.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_exchange.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_exchange_transport.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_retrieval_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xml/xml.dart';

const _success = '<RESULTAT><CR><CodeCR>00</CodeCR></CR><INDIVIDU>'
    '<INSACTIF><IdIndividu><NumIdentifiant>1140263220833</NumIdentifiant>'
    '<Cle>56</Cle></IdIndividu><OID>1.2.250.1.213.1.4.8</OID></INSACTIF>'
    '<TIQ><NomNaissance>DE VINCI</NomNaissance>'
    '<ListePrenom>LEONARDO PIERO</ListePrenom><Sexe>M</Sexe>'
    '<DateNaissance>2014-02-01</DateNaissance>'
    '<LieuNaissance>63220</LieuNaissance></TIQ></INDIVIDU></RESULTAT>';

String _reply(String code) => code == '00'
    ? _success
    : '<RESULTAT><CR><CodeCR>$code</CodeCR></CR></RESULTAT>';

/// Exercises the real name/place orchestration, envelope builder and exchange
/// transport. Replaces only the per-call CPS/signing boundary with test data.
/// No real card, signature or network is used by these tests.
class _NoCardService extends PatientInsiRetrievalService {
  _NoCardService(List<Object> replies) {
    client = MockClient((_) async {
      final next = replies[networkCalls++];
      if (next is! String) throw next;
      return http.Response(_reply(next), 200);
    });
  }

  late final http.Client client;
  int networkCalls = 0;
  int preparedCalls = 0;

  @override
  Future<InsiRetrievalResponse> retrieveWithTraits({
    required String birthLastName,
    required String firstName,
    required String sexCode,
    required String birthDate,
    String? birthPlaceCode,
    PatientInsiCr01Injection? injection,
    String? requestVariant,
    required String pin,
    required Future<void> Function(InsiExchange) retainExchange,
  }) {
    final body = const PatientFrInsiWsIns2RequestBuilder().buildBody(
      birthLastName: birthLastName,
      firstNames: [firstName],
      sexCode: sexCode,
      birthDate: birthDate,
      birthPlaceCode: birthPlaceCode,
    );
    final id = 'test-${++preparedCalls}';
    final xml = PatientInsiRetrievalService.buildTraitsRequest(
      body,
      {'professional': '899700870597', 'authorization': 'TEST',
        'version': '1.0.3', 'instance': 'test-instance'},
      '<Assertion xmlns="urn:oasis:names:tc:SAML:2.0:assertion" ID="PS-$id"/>',
      DateTime.utc(2026, 12, 14),
      id,
    );
    return PatientInsiExchangeTransport(client: client).send<InsiRetrievalResponse>(
      id: id,
      message: http.Request('POST', Uri.parse(PatientInsiRetrievalService.endpoint))
        ..body = xml,
      injection: injection,
      requestVariant: requestVariant,
      retainExchange: retainExchange,
      interpret: (exchange) => InsiRetrievalResponse(
        id: id,
        xml: exchange.responseXml!,
        requestHash: InsiExchange.digest(xml),
        professional: '899700870597',
        receivedAt: exchange.recordedAt,
        result: const PatientFrInsiResponseParser()
            .parseXml(exchange.responseXml!).result!,
      ),
    );
  }
}

void main() {
  Future<InsiRetrievalResponse> search(
    _NoCardService service,
    List<InsiExchange> exchanges, {
    String? place = '63220',
    List<String> names = const ['LEONARDO'],
    Future<void> Function(InsiExchange)? retain,
  }) => service.retrieveWithGivenNames(
        birthLastName: 'DE VINCI',
        firstNames: names,
        sexCode: 'M',
        birthDate: '2014-02-01',
        birthPlaceCode: place,
        pin: 'unused',
        retainExchange: retain ?? (exchange) async { exchanges.add(exchange); },
      );

  List<XmlElement> elements(InsiExchange exchange, String name) =>
      XmlDocument.parse(exchange.requestXml).descendants
          .whereType<XmlElement>().where((e) => e.name.local == name).toList();

  test('2.06 case 2 retains CR02 without place then CR00 with place', () async {
    final service = _NoCardService(['02', '00']);
    addTearDown(service.client.close);
    final exchanges = <InsiExchange>[];
    final result = await search(service, exchanges);
    expect(result.result.isSuccess, isTrue);
    expect(result.result.insNumber, '1140263220833');
    expect(service.networkCalls, 2);
    expect(exchanges, hasLength(2));
    expect(elements(exchanges.first, 'LieuNaissance'), isEmpty);
    expect(elements(exchanges.last, 'LieuNaissance').single.innerText, '63220');
    expect(exchanges.first.responseXml, contains('<CodeCR>02</CodeCR>'));
    expect(exchanges.last.responseXml, contains('<CodeCR>00</CodeCR>'));
    expect(exchanges.map((e) => e.id).toSet(), hasLength(2));
    expect(exchanges.first.requestVariant, contains('sans lieu de naissance'));
    expect(exchanges.last.requestVariant, contains('lieu de naissance : 63220'));
    for (final exchange in exchanges) {
      expect(exchange.httpStatus, 200);
      expect(elements(exchange, 'COUVERTURE').single.children, isEmpty);
      expect(elements(exchange, 'Prenom').single.innerText, 'LEONARDO');
    }
  });

  test('2.06 case 1 with no place stops on CR02', () async {
    final service = _NoCardService(['02']);
    addTearDown(service.client.close);
    final exchanges = <InsiExchange>[];
    final result = await search(service, exchanges, place: '');
    expect(result.result.isAmbiguous, isTrue);
    expect(service.networkCalls, 1);
    expect(elements(exchanges.single, 'LieuNaissance'), isEmpty);
  });

  test('a unique initial result stops even when a place was entered', () async {
    final service = _NoCardService(['00']);
    addTearDown(service.client.close);
    final exchanges = <InsiExchange>[];
    final result = await search(service, exchanges);
    expect(result.result.isSuccess, isTrue);
    expect(service.networkCalls, 1);
    expect(elements(exchanges.single, 'LieuNaissance'), isEmpty);
  });

  test('CR01 without an ambiguous result does not trigger a place retry', () async {
    final service = _NoCardService(['01']);
    addTearDown(service.client.close);
    final exchanges = <InsiExchange>[];
    final result = await search(service, exchanges);
    expect(result.result.isNotFound, isTrue);
    expect(service.networkCalls, 1);
  });

  test('an unresolved place search is not repeated', () async {
    final service = _NoCardService(['02', '02']);
    addTearDown(service.client.close);
    final result = await search(service, []);
    expect(result.result.isAmbiguous, isTrue);
    expect(service.networkCalls, 2);
  });

  test('each name and all names are tried in order before using the place', () async {
    final service = _NoCardService(['02', '01', '01', '00']);
    addTearDown(service.client.close);
    final exchanges = <InsiExchange>[];
    final result = await search(service, exchanges, names: ['LEONARDO', 'PIERO']);
    expect(result.result.isSuccess, isTrue);
    expect(exchanges.map((e) => elements(e, 'Prenom').single.innerText).toList(),
        ['LEONARDO', 'PIERO', 'LEONARDO PIERO', 'LEONARDO']);
    for (final exchange in exchanges.take(3)) {
      expect(elements(exchange, 'LieuNaissance'), isEmpty);
    }
    expect(elements(exchanges.last, 'LieuNaissance').single.innerText, '63220');
  });

  test('technical failure on either call stops the search', () async {
    for (final failOnSecondCall in [false, true]) {
      final service = _NoCardService([
        if (failOnSecondCall) '02',
        StateError('Test transport failure'),
      ]);
      try {
        await expectLater(search(service, []), throwsStateError);
        expect(service.networkCalls, failOnSecondCall ? 2 : 1);
      } finally {
        service.client.close();
      }
    }
  });

  test('an archive failure stops before the second call', () async {
    final service = _NoCardService(['02']);
    addTearDown(service.client.close);
    await expectLater(search(service, [], retain: (_) async {
      throw StateError('Test archive failure');
    }), throwsStateError);
    expect(service.networkCalls, 1);
  });

  test('an invalid place is rejected before any prepared call', () {
    final service = _NoCardService([]);
    addTearDown(service.client.close);
    expect(() => service.retrieveWithGivenNames(
      birthLastName: 'DE VINCI', firstNames: ['LEONARDO'],
      sexCode: 'M', birthDate: '2014-02-01', birthPlaceCode: 'INVALID',
      pin: 'unused', retainExchange: (_) async {},
    ), throwsArgumentError);
    expect(service.preparedCalls, 0);
    expect(service.networkCalls, 0);
  });

  testWidgets('PIN dialog explains the two-stage search before execution', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: PatientInsiPinDialog(
        patient: 'DE VINCI LEONARDO', withVitale: false,
        isFictitiousTest: true, maxTraitAttempts: 2, refineWithBirthPlace: true,
      ),
    )));
    expect(find.textContaining('Jusqu’à 2 appel(s) INSi'), findsOneWidget);
    expect(find.textContaining('La recherche commence sans lieu de naissance.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
