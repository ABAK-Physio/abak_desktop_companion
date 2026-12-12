import 'dart:io';

import 'package:abak_desktop_companion/core/database/database_service.dart';
import 'package:abak_desktop_companion/features/patients/data/patient_repository.dart';
import 'package:abak_desktop_companion/features/patients/models/patient.dart';
import 'package:abak_desktop_companion/features/patients/services/patient_name_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this.directory);
  final String directory;

  @override
  Future<String?> getApplicationSupportPath() async => directory;
}

Patient _patient({
  String id = 'ruth',
  String lastName = 'DE VINCI',
  String firstName = 'Ruth',
  String? birthLastName = 'NESSI',
  int? archivedAt,
}) => Patient(
  patientId: id,
  lastName: lastName,
  firstName: firstName,
  birthLastName: birthLastName,
  birthDate: '1977-07-14',
  sexCode: 'F',
  createdAt: 1,
  archivedAt: archivedAt,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('both surnames and first name find the same patient once', () {
    final patients = [_patient(), _patient(id: 'other', lastName: 'AUTRE',
      firstName: 'Anne', birthLastName: null)];
    for (final query in ['DE VINCI', 'nessi', 'ruth', 'NESSI RUTH', 'RUTH NESSI']) {
      expect(patients.where((p) => PatientNameSearch.matches(p, query))
          .map((p) => p.patientId), ['ruth'], reason: query);
    }
    expect(PatientNameSearch.matches(patients.first, 'NESSI ANNE'), isFalse);
    expect(PatientNameSearch.matches(patients.first, 'INCONNU'), isFalse);
  });

  test('local search tolerates accents and compound-name punctuation', () {
    final patient = _patient(lastName: 'D’Artagnan',
      firstName: 'Jean‑Émile', birthLastName: 'LÆTITIA');
    for (final query in ["d'artagnan", 'JEAN EMILE', 'artagnan émile',
      'laetitia jean', 'Jean E\u0301mile']) {
      expect(PatientNameSearch.matches(patient, query), isTrue, reason: query);
    }
    expect(patient.firstName, 'Jean‑Émile');
    expect(patient.lastName, 'D’Artagnan');
  });

  test('blank queries and missing birth names keep existing patients searchable', () {
    final patient = _patient(birthLastName: null);
    expect(PatientNameSearch.matches(patient, '  '), isTrue);
    expect(PatientNameSearch.matches(patient, 'VINCI'), isTrue);
    expect(PatientNameSearch.matches(patient, 'NESSI'), isFalse);
  });

  test('secondary birth name is shown only when distinct', () {
    expect(PatientNameSearch.distinctBirthName(_patient()), 'NESSI');
    expect(PatientNameSearch.distinctBirthName(
      _patient(birthLastName: ' de   vinci ')), isNull);
    expect(PatientNameSearch.distinctBirthName(
      _patient(birthLastName: '  ')), isNull);
    expect(PatientNameSearch.distinctBirthName(
      _patient(birthLastName: null)), isNull);
  });

  test('birth-name projection is read but never written into the patients table', () {
    final original = _patient();
    final hydrated = Patient.fromMap({
      ...original.toMap(), 'birth_last_name': 'NESSI',
    });
    expect(hydrated.birthLastName, 'NESSI');
    expect(hydrated.toMap(), original.toMap());
    expect(hydrated.toMap().containsKey('birth_last_name'), isFalse);
    expect(Patient.fromMap(original.toMap()).birthLastName, isNull);
  });

  group('database lists', () {
    late Directory temporaryDirectory;
    late PathProviderPlatform previousProvider;
    final repository = PatientRepository();

    setUp(() async {
      temporaryDirectory = await Directory.systemTemp.createTemp('abak_names_');
      previousProvider = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TestPathProvider(temporaryDirectory.path);
      final db = await DatabaseService.database;
      for (final patient in [
        _patient(),
        _patient(id: 'no-identity', lastName: 'AUTRE', birthLastName: null),
        _patient(id: 'empty-birth-name', lastName: 'BETA', birthLastName: null),
        _patient(id: 'archived', lastName: 'ARCHIVE', archivedAt: 2),
      ]) {
        await db.insert('patients', patient.toMap());
      }
      await db.insert('patient_fr_health_identity', {
        'patient_id': 'ruth', 'birth_last_name': 'NESSI',
      });
      await db.insert('patient_fr_health_identity', {
        'patient_id': 'empty-birth-name', 'birth_last_name': null,
      });
      await db.insert('patient_fr_health_identity', {
        'patient_id': 'archived', 'birth_last_name': 'NESSI',
      });
    });

    tearDown(() async {
      await DatabaseService.closeDatabase();
      PathProviderPlatform.instance = previousProvider;
      await temporaryDirectory.delete(recursive: true);
    });

    test('active list joins birth names without losing or duplicating patients', () async {
      final db = await DatabaseService.database;
      final before = await db.query('patient_fr_health_identity');
      for (final patients in [
        await repository.getAllPatients(), await repository.getPatients(),
      ]) {
        expect(patients.map((p) => p.patientId),
            ['no-identity', 'empty-birth-name', 'ruth']);
        expect(patients.where((p) => PatientNameSearch.matches(p, 'NESSI'))
            .map((p) => p.patientId), ['ruth']);
        expect(patients.first.birthLastName, isNull);
        expect(patients.last.lastName, 'DE VINCI');
        expect(patients.last.birthLastName, 'NESSI');
      }
      expect(await db.query('patient_fr_health_identity'), before);
      // List search does not broaden automatic identity matching.
      expect(await repository.findPatientsByIdentity(lastName: 'NESSI',
        firstName: 'Ruth', birthDate: '1977-07-14'), isEmpty);
    });

    test('archived list searches birth names while keeping archive isolation', () async {
      final patients = await repository.getArchivedPatients();
      expect(patients.map((p) => p.patientId), ['archived']);
      expect(patients.single.isArchived, isTrue);
      expect(PatientNameSearch.matches(patients.single, 'NESSI RUTH'), isTrue);
      expect((await repository.getAllPatients())
          .any((p) => p.patientId == 'archived'), isFalse);
    });
  });
}
