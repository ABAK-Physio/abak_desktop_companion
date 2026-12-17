import 'package:abak_vitale/abak_vitale.dart';
import 'package:abak_desktop_companion/features/cps/cps_operation_lease.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_retrieval_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:xml/xml.dart';

VitaleIdentity card({String serial = '468878766', String firstName = 'DONATELLO',
    int rank = 2}) => VitaleIdentity(
  cardSerial: serial, nir: '2770763220829', birthOrder: rank,
  birthDateRaw: '07082010', lastName: 'DE VINCI', firstName: firstName,
);

class ConfiguredService extends PatientInsiRetrievalService {
  ConfiguredService({required super.readVitale, required super.clock});

  @override
  Future<Map<String, String>> configuration() async => {
    'professional': '899700870597', 'billing': '2007070592', 'sector': 'SA07',
    'authorization': 'SYNTHETIC TEST', 'instance': 'synthetic-instance',
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final initial = DateTime.utc(2026, 12, 16, 8);

  test('a fresh single-slot preparation does not reread the card', () async {
    var now = initial;
    var reads = 0;
    final service = PatientInsiRetrievalService(clock: () => now,
      readVitale: () async { reads++; return [card()]; });
    final p = await service.prepareVitale(card());
    now = initial.add(const Duration(seconds: 30));
    expect(await service.renewVitaleIfExpired(p), isFalse);
    expect(reads, 1);
    expect(p.wasRenewed, isFalse);
    expect(p.readAt, initial);
  });

  test('1.02 case 2 renews after 21 minutes from a real same-card read', () async {
    var now = initial;
    var reads = 0;
    final service = PatientInsiRetrievalService(clock: () => now,
      readVitale: () async {
        reads++;
        expect(CpsOperationLease.inUse, isTrue);
        return [card(firstName: 'RUTH', rank: 1), card()];
      });
    final p = await service.prepareVitale(card());
    now = initial.add(const Duration(minutes: 21));
    expect(await service.renewVitaleIfExpired(p), isTrue);
    expect(reads, 2);
    expect(p.initialReadAt, initial);
    expect(p.readAt, now);
    expect(p.wasRenewed, isTrue);
    expect(p.card.firstName, 'DONATELLO');
    expect(p.card.birthOrder, 2);
    expect(CpsOperationLease.inUse, isFalse);
  });

  test('the exact local freshness boundary triggers renewal', () async {
    var now = initial;
    var reads = 0;
    final service = PatientInsiRetrievalService(clock: () => now,
      readVitale: () async { reads++; return [card()]; });
    final p = await service.prepareVitale(card());
    now = initial.add(InsiVitalePreparation.maxAge);
    expect(await service.renewVitaleIfExpired(p), isTrue);
    expect(reads, 2);
  });

  for (final entry in <String, List<VitaleIdentity>>{
    'removed card': [],
    'replaced card': [card(serial: '468878744')],
    'different beneficiary': [card(firstName: 'RUTH', rank: 1)],
    'changed beneficiary data': [card(firstName: 'AUTRE')],
    'duplicate beneficiary': [card(), card()],
  }.entries) {
    test('${entry.key} prevents renewal without refreshing the cache', () async {
      var now = initial;
      var reads = 0;
      final service = PatientInsiRetrievalService(clock: () => now,
        readVitale: () async => ++reads == 1 ? [card()] : entry.value);
      final p = await service.prepareVitale(card());
      now = initial.add(const Duration(minutes: 21));
      await expectLater(service.renewVitaleIfExpired(p), throwsStateError);
      expect(p.readAt, initial);
      expect(p.wasRenewed, isFalse);
      expect(CpsOperationLease.inUse, isFalse);
    });
  }

  test('a reader failure is not retried and leaves the preparation expired', () async {
    var now = initial;
    var reads = 0;
    final service = PatientInsiRetrievalService(clock: () => now,
      readVitale: () async {
        if (++reads == 1) return [card()];
        throw const FormatException('Synthetic reader failure');
      });
    final p = await service.prepareVitale(card());
    now = initial.add(const Duration(minutes: 21));
    await expectLater(service.renewVitaleIfExpired(p), throwsStateError);
    expect(reads, 2);
    expect(p.readAt, initial);
    expect(() => p.ensureFresh(now), throwsStateError);
    expect(CpsOperationLease.inUse, isFalse);
  });

  test('an excessively slow new read cannot renew the preparation', () async {
    var now = initial;
    var reads = 0;
    final service = PatientInsiRetrievalService(clock: () => now,
      readVitale: () async {
        if (++reads == 2) now = now.add(InsiVitalePreparation.maxAge);
        return [card()];
      });
    final p = await service.prepareVitale(card());
    now = initial.add(const Duration(minutes: 21));
    await expectLater(service.renewVitaleIfExpired(p), throwsStateError);
    expect(p.readAt, initial);
    expect(CpsOperationLease.inUse, isFalse);
  });

  test('a future reading is rejected without a new hardware call', () async {
    var now = initial;
    var reads = 0;
    final service = PatientInsiRetrievalService(clock: () => now,
      readVitale: () async { reads++; return [card()]; });
    final p = await service.prepareVitale(card());
    now = initial.subtract(const Duration(seconds: 1));
    await expectLater(service.renewVitaleIfExpired(p), throwsStateError);
    expect(reads, 1);
    expect(CpsOperationLease.inUse, isFalse);
  });

  test('renewal within a CPS operation reuses its lease without releasing it', () async {
    var now = initial;
    final service = PatientInsiRetrievalService(clock: () => now,
      readVitale: () async => [card()]);
    final p = await service.prepareVitale(card());
    final lease = CpsOperationLease.acquire();
    try {
      now = initial.add(const Duration(minutes: 21));
      expect(await service.renewVitaleIfExpired(p, lease: lease), isTrue);
      expect(lease.active, isTrue);
      expect(CpsOperationLease.inUse, isTrue);
    } finally { lease.release(); }
  });

  test('another operation prevents an unleased renewal', () async {
    var now = initial;
    var reads = 0;
    final service = PatientInsiRetrievalService(clock: () => now,
      readVitale: () async { reads++; return [card()]; });
    final p = await service.prepareVitale(card());
    final owner = CpsOperationLease.acquire();
    try {
      now = initial.add(const Duration(minutes: 21));
      await expectLater(service.renewVitaleIfExpired(p), throwsStateError);
      expect(reads, 1);
      expect(owner.active, isTrue);
    } finally { owner.release(); }
  });

  test('renewal never resets the original one-submission guard', () async {
    var now = initial;
    final service = PatientInsiRetrievalService(clock: () => now,
      readVitale: () async => [card()]);
    final p = await service.prepareVitale(card());
    p.take(now);
    now = initial.add(const Duration(minutes: 21));
    await service.renewVitaleIfExpired(p);
    expect(() => p.take(now), throwsStateError);
    expect(() => service.retrieve(preparation: p, pin: '1234',
      retainExchange: (_) async {}), throwsStateError);
  });

  test('the renewed WS_INS1 assertion contains the new read time and beneficiary', () async {
    var now = initial;
    final service = PatientInsiRetrievalService(clock: () => now,
      readVitale: () async => [card()]);
    final p = await service.prepareVitale(card());
    now = initial.add(const Duration(minutes: 21));
    await service.renewVitaleIfExpired(p);
    final xml = XmlDocument.parse(PatientInsiRetrievalService.buildRequest(
      p.card, {'professional': '899700870597', 'billing': '2007070592',
        'authorization': 'SYNTHETIC TEST', 'version': '1.0.3', 'instance': 'test'},
      '<Assertion xmlns="urn:oasis:names:tc:SAML:2.0:assertion" ID="PS-test"/>',
      now, 'renewed-message', vitaleReadAt: p.readAt));
    final assertion = xml.descendants.whereType<XmlElement>()
      .where((e) => e.name.local == 'Assertion').singleWhere((e) =>
        e.descendants.whereType<XmlElement>().any((v) =>
          v.name.local == 'NameID' && v.getAttribute('NameQualifier') == 'VITALE'));
    expect(assertion.getAttribute('IssueInstant'), now.toIso8601String());
    expect(assertion.getAttribute('IssueInstant'), isNot(initial.toIso8601String()));
    expect(assertion.descendants.whereType<XmlElement>()
      .singleWhere((e) => e.name.local == 'NameID').innerText, '468878766');
    expect(xml.descendants.whereType<XmlElement>()
      .singleWhere((e) => e.name.local == 'DateNaissance').innerText, '2010-08-07');
    expect(xml.descendants.whereType<XmlElement>()
      .singleWhere((e) => e.name.local == 'RangNaissance').innerText, '2');
  });

  test('retrieve renews before CPS access and never retries a CPS failure', () async {
    var now = initial;
    final events = <String>[];
    var archived = 0;
    PackageInfo.setMockInitialValues(appName: 'ABAK', packageName: 'synthetic',
      version: '1.0.3', buildNumber: '25', buildSignature: '');
    const channel = MethodChannel('abak_dmp_fr');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      events.add(call.method);
      throw PlatformException(code: 'SYNTHETIC_STOP', message: 'No card used');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final service = ConfiguredService(clock: () => now,
      readVitale: () async { events.add('vitale'); return [card()]; });
    final p = await service.prepareVitale(card());
    now = initial.add(const Duration(minutes: 21));
    await expectLater(service.retrieve(preparation: p, pin: '1234',
      retainExchange: (_) async { archived++; }), throwsA(isA<PlatformException>()));
    expect(events, ['vitale', 'vitale', 'readCpsProfile']);
    expect(p.readAt, now);
    expect(archived, 0);
    expect(CpsOperationLease.inUse, isFalse);
    expect(() => service.retrieve(preparation: p, pin: '1234',
      retainExchange: (_) async {}), throwsStateError);
  });
}
