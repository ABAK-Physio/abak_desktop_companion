import 'package:flutter_test/flutter_test.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_fr_insi_result_parser.dart';

void main() {
  const parser = PatientFrInsiResultParser();

  String history({
    String number = '2090763220834',
    String key = '39',
    String dates = '<r:DateDeb>2019-03-01</r:DateDeb>'
        '<r:DateFin>2019-02-28</r:DateFin>',
  }) => '<r:INSHISTO><r:IdIndividu>'
      '<r:NumIdentifiant>$number</r:NumIdentifiant><r:Cle>$key</r:Cle>'
      '</r:IdIndividu><r:OID>1.2.250.1.213.1.4.8</r:OID>'
      '$dates</r:INSHISTO>';

  String response(String historical, {String code = '00'}) => '''
<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope"
    xmlns:r="http://www.cnamts.fr/INSiResultat">
  <s:Body><r:RESULTAT><r:CR><r:CodeCR>$code</r:CodeCR></r:CR>
    <r:INDIVIDU>
      <r:INSACTIF><r:IdIndividu>
        <r:NumIdentifiant>1090763220834</r:NumIdentifiant><r:Cle>89</r:Cle>
      </r:IdIndividu><r:OID>1.2.250.1.213.1.4.8</r:OID></r:INSACTIF>
      $historical
      <r:TIQ><r:NomNaissance>ECETINSI</r:NomNaissance>
        <r:ListePrenom>PIERRE-ALAIN MURIEL FLORIANT</r:ListePrenom>
        <r:Sexe>M</r:Sexe><r:DateNaissance>2009-07-14</r:DateNaissance>
        <r:LieuNaissance>63220</r:LieuNaissance>
      </r:TIQ>
    </r:INDIVIDU>
  </r:RESULTAT></s:Body>
</s:Envelope>
''';

  test('reads active and historical INS separately with original dates', () {
    final result = parser.parseXml(response(history()));
    expect(result.isSuccess, isTrue);
    expect(result.insNumber, '1090763220834');
    expect(result.insKey, '89');
    expect(result.insOid, '1.2.250.1.213.1.4.8');
    expect(result.birthLastName, 'ECETINSI');
    expect(result.birthFirstNames, 'PIERRE-ALAIN MURIEL FLORIANT');
    expect(result.historicalIns, hasLength(1));
    final previous = result.historicalIns.single;
    expect(previous.insNumber, '2090763220834');
    expect(previous.insKey, '39');
    expect(previous.insOid, '1.2.250.1.213.1.4.8');
    // The test service returns these inverted dates: preserve its evidence.
    expect(previous.startDate, '2019-03-01');
    expect(previous.endDate, '2019-02-28');
    expect(() => result.historicalIns.clear(), throwsUnsupportedError);
  });

  test('reads all historical identifiers without replacing the active INS', () {
    final result = parser.parseXml(response(
      history() + history(number: '2090763220888', key: '82'),
    ));
    expect(result.insNumber, '1090763220834');
    expect(result.historicalIns.map((value) => value.insNumber),
        ['2090763220834', '2090763220888']);
  });

  test('keeps responses without historical INS compatible', () {
    final result = parser.parseXml(response(''));
    expect(result.isSuccess, isTrue);
    expect(result.insNumber, '1090763220834');
    expect(result.historicalIns, isEmpty);
  });

  test('does not invent missing historical dates', () {
    final previous = parser.parseXml(response(history(dates: '')))
        .historicalIns.single;
    expect(previous.startDate, isNull);
    expect(previous.endDate, isNull);
  });

  test('rejects an incomplete historical identifier', () {
    final incomplete = history().replaceFirst('<r:Cle>39</r:Cle>', '');
    expect(() => parser.parseXml(response(incomplete)), throwsFormatException);
  });

  test('rejects duplicate values inside a historical identifier', () {
    final duplicate = history().replaceFirst('<r:Cle>39</r:Cle>',
        '<r:Cle>39</r:Cle><r:Cle>40</r:Cle>');
    expect(() => parser.parseXml(response(duplicate)), throwsFormatException);
  });

  test('keeps negative responses without an acquired identity', () {
    for (final code in ['01', '02']) {
      final result = parser.parseXml(response(history(), code: code));
      expect(result.isSuccess, isFalse);
      expect(result.insNumber, isNull);
      expect(result.historicalIns, isEmpty);
    }
  });
}
