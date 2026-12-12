import 'package:abak_vitale/abak_vitale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import 'package:abak_desktop_companion/features/cps/cps_operation_lease.dart';
import 'package:abak_desktop_companion/features/patients/screens/patient_insi_dialogs.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_retrieval_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  VitaleIdentity card({String serial = '123456789', String firstName = 'RUTH'}) =>
      VitaleIdentity(
        cardSerial: serial, nir: '2770763220829', birthOrder: 1,
        birthDateRaw: '14071977', lastName: 'DE VINCI', firstName: firstName,
      );

  test('fresh Vitale reading is checked and the card lease released before the CPS step', () async {
    final now = DateTime.utc(2026, 12, 8, 10);
    var reads = 0;
    final service = PatientInsiRetrievalService(
      clock: () => now,
      readVitale: () async {
        reads++;
        expect(CpsOperationLease.inUse, isTrue);
        return [card(firstName: 'AUTRE'), card()];
      },
    );
    final preparation = await service.prepareVitale(card());
    expect(reads, 1);
    expect(preparation.card.firstName, 'RUTH');
    expect(preparation.readAt, now);
    expect(CpsOperationLease.inUse, isFalse);
  });

  test('a substituted card is rejected before the CPS step', () async {
    final service = PatientInsiRetrievalService(
      readVitale: () async => [card(serial: '987654321')],
    );
    await expectLater(service.prepareVitale(card()), throwsStateError);
    expect(CpsOperationLease.inUse, isFalse);
  });

  test('a different beneficiary on the expected card is rejected', () async {
    final service = PatientInsiRetrievalService(
      readVitale: () async => [card(firstName: 'AUTRE')],
    );
    await expectLater(service.prepareVitale(card()), throwsStateError);
    expect(CpsOperationLease.inUse, isFalse);
  });

  test('a failed native reading releases the lease and yields no preparation', () async {
    final service = PatientInsiRetrievalService(
      readVitale: () async => throw Exception('native failure'),
    );
    await expectLater(service.prepareVitale(card()), throwsA(isA<StateError>()
      .having((e) => e.message, 'message', contains('Aucune requête INSi envoyée'))));
    expect(CpsOperationLease.inUse, isFalse);
  });

  test('a concurrent card operation prevents a Vitale read', () async {
    var reads = 0;
    final owner = CpsOperationLease.acquire();
    try {
      final service = PatientInsiRetrievalService(readVitale: () async {
        reads++;
        return [card()];
      });
      await expectLater(service.prepareVitale(card()), throwsStateError);
      expect(reads, 0);
    } finally {
      owner.release();
    }
  });

  test('a reading which takes too long cannot be used for a card swap', () async {
    var now = DateTime.utc(2026, 12, 8, 10);
    final service = PatientInsiRetrievalService(
      clock: () => now,
      readVitale: () async {
        now = now.add(InsiVitalePreparation.maxAge);
        return [card()];
      },
    );
    await expectLater(service.prepareVitale(card()), throwsStateError);
    expect(CpsOperationLease.inUse, isFalse);
  });

  test('an expired or future-dated preparation is rejected before retrieving', () async {
    var now = DateTime.utc(2026, 12, 8, 10);
    final service = PatientInsiRetrievalService(
      clock: () => now, readVitale: () async => [card()],
    );
    final expired = await service.prepareVitale(card());
    now = now.add(InsiVitalePreparation.maxAge);
    expect(() => service.retrieve(
      preparation: expired, pin: 'unused', retainExchange: (_) async {},
    ), throwsStateError);
    final future = await service.prepareVitale(card());
    now = now.subtract(const Duration(seconds: 1));
    expect(() => service.retrieve(
      preparation: future, pin: 'unused', retainExchange: (_) async {},
    ), throwsStateError);
  });

  test('one preparation cannot authorize a second attempt', () async {
    final now = DateTime.utc(2026, 12, 8, 10);
    final service = PatientInsiRetrievalService(
      clock: () => now, readVitale: () async => [card()],
    );
    final preparation = await service.prepareVitale(card());
    expect(preparation.take(now).firstName, 'RUTH');
    expect(() => service.retrieve(
      preparation: preparation, pin: 'unused', retainExchange: (_) async {},
    ), throwsStateError);
  });

  test('WS_INS1 preserves the Vitale read time while the PS assertion is fresh', () {
    final readAt = DateTime.utc(2026, 12, 8, 10);
    final signedAt = readAt.add(const Duration(seconds: 40));
    final doc = XmlDocument.parse(PatientInsiRetrievalService.buildRequest(
      card(), {'professional': '899700870597', 'billing': '2007070592',
        'authorization': 'TEST', 'version': '1.0.3', 'instance': 'test'},
      '<Assertion xmlns="urn:oasis:names:tc:SAML:2.0:assertion" '
        'ID="PS-test" IssueInstant="${signedAt.toIso8601String()}">'
        '<Subject><NameID NameQualifier="CPS">899700870597</NameID></Subject>'
        '</Assertion>',
      signedAt, 'test-message', vitaleReadAt: readAt,
    ));
    final assertions = doc.descendants.whereType<XmlElement>()
      .where((e) => e.name.local == 'Assertion').toList();
    final ps = assertions.singleWhere((e) => e.getAttribute('ID') == 'PS-test');
    final vitale = assertions.singleWhere((e) => e.descendants
      .whereType<XmlElement>().any((n) => n.name.local == 'NameID' &&
        n.getAttribute('NameQualifier') == 'VITALE'));
    expect(ps.getAttribute('IssueInstant'), signedAt.toIso8601String());
    expect(vitale.getAttribute('IssueInstant'), readAt.toIso8601String());
    expect(vitale.descendants.whereType<XmlElement>()
      .singleWhere((e) => e.name.local == 'NameID').innerText, '123456789');
    expect(doc.descendants.whereType<XmlElement>()
      .singleWhere((e) => e.name.local == 'RECVITALE'), isNotNull);
  });

  Future<void> openVitaleStep(WidgetTester tester, ValueChanged<bool?> onDone) async {
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) =>
      Scaffold(body: TextButton(
        onPressed: () async => onDone(await showDialog<bool>(
          context: context,
          builder: (_) => const PatientInsiVitaleReadDialog(
            patient: 'DE VINCI RUTH', isFictitiousTest: true),
        )),
        child: const Text('Ouvrir'),
      )),
    )));
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('the Vitale step can be cancelled before asking for a PIN', (tester) async {
    bool? accepted;
    await openVitaleStep(tester, (v) => accepted = v);
    expect(find.textContaining('carte Vitale de test uniquement'), findsOneWidget);
    expect(find.text('PIN de la CPS'), findsNothing);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(accepted, isFalse);
  });

  testWidgets('reading the Vitale requires an explicit confirmation', (tester) async {
    bool? accepted;
    await openVitaleStep(tester, (v) => accepted = v);
    expect(accepted, isNull);
    await tester.tap(find.text('Lire la carte Vitale'));
    await tester.pumpAndSettle();
    expect(accepted, isTrue);
  });

  testWidgets('the CPS step explains the swap and keeps fictional tests separate', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: PatientInsiPinDialog(patient: 'DE VINCI RUTH', isFictitiousTest: true),
    )));
    expect(find.text('Étape 2 — Insérer la CPS'), findsOneWidget);
    expect(find.textContaining('remplacez la carte Vitale par la CPS'), findsOneWidget);
    expect(find.textContaining('sans rattachement ni qualification'), findsOneWidget);
    final send = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Interroger INSi'));
    expect(send.onPressed, isNull);
  });
}
