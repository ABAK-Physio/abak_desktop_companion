import 'package:abak_desktop_companion/features/patients/models/patient_fr_insi_ps_assertion_data.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_pkcs11_signing_certificate_service.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_ps_assertion_signing_service.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_insi_cps_signer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('abak_dmp_fr');
  const pin = '1234'; // Synthetic test input, no card is used.
  const id = '899700870597';
  const cert = 'Ag==';
  const info = '<ds:SignedInfo>exact\nbytes</ds:SignedInfo>';
  const signer = PatientInsiCpsSigner(
    pin: pin, certificate: cert, professional: id,
  );
  final calls = <MethodCall>[];
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  String? signature;
  late Map<String, dynamic> verdict;
  PlatformException? failure;

  setUp(() {
    calls.clear();
    signature = 'Kg==';
    verdict = {'success': true, 'verified': true};
    failure = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'getPkcs11SigningCertificate':
          return {'success': true, 'certificateBase64': cert};
        case 'signInsiPsAssertion':
          if (failure != null) throw failure!;
          return signature;
        case 'verifyInsiPsSignature':
          return verdict;
        default:
          throw MissingPluginException('Unexpected method');
      }
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('certificate request is bound to the professional read from the CPS', () async {
    final result = await const PatientFrInsiPkcs11SigningCertificateService()
        .getCertificate(pin: pin, expectedNationalId: id);
    expect(result['certificateBase64'], cert);
    expect(calls.single.method, 'getPkcs11SigningCertificate');
    expect(calls.single.arguments, {'pin': pin, 'expectedNationalId': id});
  });

  test('INSi signs exact canonical bytes and verifies the prepared certificate without PIN', () async {
    expect(await signer.sign(canonicalSignedInfo: info), 'Kg==');
    expect(calls.map((c) => c.method), ['signInsiPsAssertion', 'verifyInsiPsSignature']);
    expect(calls.first.arguments, {
      'pin': pin, 'canonicalSignedInfo': info,
      'expectedNationalId': id, 'certificateBase64': cert,
    });
    expect(calls.last.arguments, {
      'canonicalSignedInfo': info, 'signatureBase64': 'Kg==', 'certificateBase64': cert,
    });
  });

  test('a refused signature is propagated without retry or verification', () async {
    failure = PlatformException(code: 'CPS_READ_FAILED', message: 'C_SignInit refused');
    await expectLater(signer.sign(canonicalSignedInfo: info), throwsA(isA<PlatformException>()));
    expect(calls.length, 1);
  });

  for (final value in <String?>[null, '']) {
    test('an absent signature is rejected before public verification ($value)', () async {
      signature = value;
      await expectLater(signer.sign(canonicalSignedInfo: info), throwsStateError);
      expect(calls.length, 1);
    });
  }

  for (final check in [
    {'success': true, 'verified': false},
    {'success': false, 'verified': true},
    <String, bool>{},
  ]) {
    test('failed or incomplete verification prevents use of the signature ($check)', () async {
      verdict = check;
      await expectLater(signer.sign(canonicalSignedInfo: info), throwsStateError);
      expect(calls.length, 2);
    });
  }

  test('incomplete preparation never calls the native channel', () async {
    await expectLater(signer.sign(canonicalSignedInfo: ''), throwsStateError);
    await expectLater(const PatientInsiCpsSigner(
      pin: pin, certificate: '', professional: id,
    ).sign(canonicalSignedInfo: info), throwsStateError);
    expect(calls, isEmpty);
  });

  test('signed assertion keeps RSA-SHA256 and the exact verified SignedInfo', () async {
    final xml = await const PatientFrInsiPsAssertionSigningService(signer: signer)
        .buildSignedAssertion(
      data: PatientFrInsiPsAssertionData(
        assertionId: '_synthetic', issueInstant: DateTime.utc(2026, 12, 12),
        issuer: 'CN=$id', professionalId: id,
        billingIdentifier: '2007070592', activitySector: 'SA07',
      ),
      x509Certificate: cert,
    );
    final doc = XmlDocument.parse(xml);
    final method = doc.descendants.whereType<XmlElement>()
        .singleWhere((e) => e.name.local == 'SignatureMethod');
    expect(method.getAttribute('Algorithm'),
        'http://www.w3.org/2001/04/xmldsig-more#rsa-sha256');
    final signed = calls.first.arguments as Map;
    final verified = calls.last.arguments as Map;
    expect(verified['canonicalSignedInfo'], signed['canonicalSignedInfo']);
    expect(doc.descendants.whereType<XmlElement>()
        .singleWhere((e) => e.name.local == 'SignatureValue').innerText, 'Kg==');
  });
}
