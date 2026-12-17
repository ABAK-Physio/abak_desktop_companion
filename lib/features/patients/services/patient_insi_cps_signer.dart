import 'package:flutter/services.dart';

import 'patient_fr_insi_ps_signer.dart';
import 'patient_fr_insi_ps_signature_verification_service.dart';

/// Signs the exact canonical INSi SignedInfo with the prepared CPS certificate.
/// The caller owns the CPS lease for preparation, signing and verification.
class PatientInsiCpsSigner implements PatientFrInsiPsSigner {
  const PatientInsiCpsSigner({
    required this.pin,
    required this.certificate,
    required this.professional,
  });

  final String pin, certificate, professional;

  @override
  Future<String> sign({required String canonicalSignedInfo}) async {
    if (canonicalSignedInfo.isEmpty || certificate.isEmpty ||
        !RegExp(r'^[0-9]{8,16}$').hasMatch(professional)) {
      throw StateError('Préparation de signature INSi incomplète.');
    }
    final signature = await const MethodChannel('abak_dmp_fr')
        .invokeMethod<String>('signInsiPsAssertion', {
          'pin': pin,
          'canonicalSignedInfo': canonicalSignedInfo,
          'expectedNationalId': professional,
          'certificateBase64': certificate,
        });
    if (signature == null || signature.isEmpty) {
      throw StateError('Signature CPS absente.');
    }
    final check = await const PatientFrInsiPsSignatureVerificationService().verify(
      canonicalSignedInfo: canonicalSignedInfo,
      signatureBase64: signature,
      certificateBase64: certificate,
    );
    if (check['success'] != true || check['verified'] != true) {
      throw StateError('La signature ne correspond pas à la CPS présentée.');
    }
    return signature;
  }
}
