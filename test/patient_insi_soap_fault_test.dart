import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_fault_parser.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_response_parser.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_exchange.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_exchange_transport.dart';

const nativeFault = '''
<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope">
  <s:Body><s:Fault>
    <s:Code><s:Value>s:Receiver</s:Value>
      <s:Subcode><s:Value>s:siram_40</s:Value></s:Subcode>
    </s:Code>
    <s:Reason><s:Text xml:lang="en">Le service est temporairement inaccessible.</s:Text></s:Reason>
    <s:Detail><Erreur xmlns="urn:siram" severite="fatale" code="insi_102">L'appel au service de recherche avec les traits d'identité renvoie une erreur technique.</Erreur></s:Detail>
  </s:Fault></s:Body>
</s:Envelope>
''';

void main() {
  const parser = PatientFrInsiFaultParser();

  test('reads the actual server Erreur attributes and SOAP Reason', () {
    final fault = parser.parseXml(nativeFault);
    expect(fault.code, 'insi_102');
    expect(fault.isFatal, isTrue);
    expect(fault.codeValue, 'Receiver');
    expect(fault.isReceiver, isTrue);
    expect(fault.subcode, 's:siram_40');
    expect(fault.reason, 'Le service est temporairement inaccessible.');
    expect(fault.description, contains('erreur technique'));
  });

  test('the common response parser keeps a technical fault separate from CR01', () {
    final response = const PatientFrInsiResponseParser().parseXml(nativeFault);
    expect(response.isFault, isTrue);
    expect(response.result, isNull);
    expect(response.fault!.code, 'insi_102');
  });

  test('legacy child-node details remain supported', () {
    const xml = '<Fault><Code><Value>Sender</Value>'
        '<Subcode><Value>siram_40</Value></Subcode></Code>'
        '<Detail><Code>insi_27</Code><Severite>erreur</Severite>'
        '<Descriptif>Champ prénom invalide.</Descriptif></Detail></Fault>';
    final fault = parser.parseXml(xml);
    expect(fault.code, 'insi_27');
    expect(fault.isSender, isTrue);
    expect(fault.isFatal, isFalse);
    expect(fault.description, 'Champ prénom invalide.');
    expect(fault.reason, isNull);
  });

  test('a namespaced Sender value is normalized for model classification', () {
    final fault = parser.parseXml(nativeFault.replaceFirst('s:Receiver', 's:Sender'));
    expect(fault.isSender, isTrue);
    expect(fault.isReceiver, isFalse);
  });

  test('missing error metadata is still rejected', () {
    expect(() => parser.parseXml(nativeFault.replaceFirst('code="insi_102"', '')),
        throwsFormatException);
    expect(() => parser.parseXml(nativeFault.replaceFirst('severite="fatale"', '')),
        throwsFormatException);
  });

  test('an absent fault is still rejected', () {
    expect(() => parser.parseXml('<RESULTAT />'), throwsFormatException);
  });

  test('HTTP500 and complete XML are retained when a technical fault aborts interpretation', () async {
    final exchanges = <InsiExchange>[];
    var networkCalls = 0;
    final client = MockClient((_) async {
      networkCalls++;
      return http.Response.bytes(
        utf8.encode(nativeFault),
        500,
        headers: {'content-type': 'application/soap+xml; charset=utf-8'},
      );
    });
    try {
      await expectLater(PatientInsiExchangeTransport(client: client).send<void>(
        id: 'fault-attempt',
        message: http.Request('POST', Uri.parse('https://example.invalid'))
          ..body = '<request />',
        interpret: (exchange) {
          final response = const PatientFrInsiResponseParser().parseXml(exchange.responseXml!);
          throw StateError('Erreur INSi (${response.fault!.code}) : ${response.fault!.description}');
        },
        retainExchange: (exchange) async => exchanges.add(exchange),
      ), throwsStateError);
      expect(networkCalls, 1);
      expect(exchanges, hasLength(1));
      expect(exchanges.single.httpStatus, 500);
      expect(exchanges.single.responseXml, nativeFault);
      expect(exchanges.single.failure, contains('insi_102'));
      expect(exchanges.single.failure, isNot(contains('illisible')));
    } finally {
      client.close();
    }
  });
}
