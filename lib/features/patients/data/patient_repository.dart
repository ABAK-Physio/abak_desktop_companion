import '../../../core/documents/document_activity_coordinator.dart';
import '../../companion_access/patient_access_service.dart';
import '../../companion_access/companion_access_service.dart';
import 'package:abak_vitale/abak_vitale.dart';
import '../services/patient_qualification_service.dart';
import '../../../core/database/database_service.dart';
import 'package:uuid/uuid.dart';

import '../models/patient.dart';

class PatientRepository {
  // Compare name formatting without changing the stored identity.
  static String normalizeIdentityName(String value) {
    return value.toUpperCase()
        .replaceAll(RegExp(r'[-\u2010-\u2015\u2212]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<List<Patient>> getAllPatients() => _getListedPatients();

  Future<List<Patient>> _getListedPatients({bool archived = false}) async {
    final db = await DatabaseService.database;
    final orderBy = archived
        ? 'p.archived_at DESC'
        : 'p.last_name COLLATE NOCASE ASC, p.first_name COLLATE NOCASE ASC';
    // One identity row at most per patient (patient_id is its primary key).
    // LEFT JOIN keeps patients whose birth identity has not been entered.
    final rows = await db.rawQuery('''
      SELECT p.*, i.birth_last_name AS birth_last_name
      FROM patients p
      LEFT JOIN patient_fr_health_identity i ON i.patient_id = p.patient_id
      WHERE p.archived_at IS ${archived ? 'NOT ' : ''}NULL
      ORDER BY $orderBy
    ''');
    return rows.map(Patient.fromMap).toList();
  }

  // Méthodes

  Future<void> deletePatientPermanently(String patientId) => DocumentActivityCoordinator.shared.activity(() async {
    final db = await DatabaseService.database;

    // Delete children explicitly: existing databases do not cascade patient
    // deletion, and foreign-key enforcement may be disabled. No archive filter
    // is applied, so both active and archived episodes are removed.
    await db.transaction((txn) async {
      const episodes =
          'SELECT care_episode_id FROM care_episodes WHERE patient_id = ?';
      const assessments =
          'SELECT assessment_id FROM care_episode_assessments '
          'WHERE care_episode_id IN ($episodes)';
      const reports =
          'SELECT report_id FROM care_episode_reports '
          'WHERE care_episode_id IN ($episodes)';
      const notes =
          'SELECT note_id FROM care_episode_notes '
          'WHERE care_episode_id IN ($episodes)';
      const results =
          'SELECT result_id FROM desktop_results '
          'WHERE patient_id = ? OR care_episode_id IN ($episodes)';
      const sessions =
          'SELECT import_session_id FROM desktop_import_sessions '
          'WHERE selected_patient_id = ? '
          'OR selected_care_episode_id IN ($episodes)';

      await txn.delete(
        'care_episode_document_edit_drafts',
        where: '(document_type = ? AND document_id IN ($assessments)) '
            'OR (document_type = ? AND document_id IN ($reports))',
        whereArgs: ['assessment', patientId, 'report', patientId],
      );
      for (final table in [
        'care_episode_report_tests',
        'care_episode_report_notes',
      ]) {
        await txn.delete(
          table,
          where: 'report_id IN ($reports)',
          whereArgs: [patientId],
        );
      }
      for (final table in [
        'care_episode_assessment_tests',
        'care_episode_assessment_notes',
      ]) {
        await txn.delete(
          table,
          where: 'assessment_id IN ($assessments)',
          whereArgs: [patientId],
        );
      }
      // Also remove references to these notes from any other document.
      for (final table in [
        'care_episode_report_notes',
        'care_episode_assessment_notes',
      ]) {
        await txn.delete(
          table,
          where: 'note_id IN ($notes)',
          whereArgs: [patientId],
        );
      }
      await txn.update(
        'care_episode_reports',
        {'source_assessment_id': null},
        where: 'source_assessment_id IN ($assessments)',
        whereArgs: [patientId],
      );
      for (final table in [
        'desktop_result_metrics',
        'desktop_result_conflicts',
      ]) {
        await txn.delete(
          table,
          where: 'result_id IN ($results)',
          whereArgs: [patientId, patientId],
        );
      }
      await txn.delete(
        'desktop_results',
        where: 'patient_id = ? OR care_episode_id IN ($episodes)',
        whereArgs: [patientId, patientId],
      );
      await txn.delete(
        'desktop_import_session_files',
        where: 'import_session_id IN ($sessions)',
        whereArgs: [patientId, patientId],
      );
      await txn.delete(
        'desktop_import_sessions',
        where: 'selected_patient_id = ? '
            'OR selected_care_episode_id IN ($episodes)',
        whereArgs: [patientId, patientId],
      );
      await txn.delete(
        'episode_documents',
        where: 'case_id IN ($episodes)',
        whereArgs: [patientId],
      );
      for (final table in [
        'care_episode_reports',
        'care_episode_assessments',
        'care_episode_notes',
        'care_episode_referring_practitioners',
        'care_episode_bodymaps',
        'assessment_template_drafts',
      ]) {
        await txn.delete(
          table,
          where: 'care_episode_id IN ($episodes)',
          whereArgs: [patientId],
        );
      }
      for (final table in [
        'companion_patient_access',
        'care_episodes',
        'patient_identity',
        'patient_attributes',
        'patient_identity_events',
        'patient_vitale_readings',
        'patient_fr_health_identity',
        'patients',
      ]) {
        await txn.delete(
          table,
          where: 'patient_id = ?',
          whereArgs: [patientId],
        );
      }
    });
  });

  Future<Patient> createPatient({
    required String? referringPractitionerId,
    required String lastName,
    required String firstName,
    String? birthDate,
    String sexCode = 'U',
    String? nir,
    VitaleIdentity? vitaleIdentity,
    DateTime? vitaleReadAt,
  }) => DocumentActivityCoordinator.shared.activity(() async {
    final db = await DatabaseService.database;
    final now = DateTime.now().millisecondsSinceEpoch;

    final patient = Patient(
      patientId: const Uuid().v4(),
      lastName: lastName,
      firstName: firstName,
      birthDate: birthDate,
      sexCode: sexCode,
      nir: nir?.trim().isEmpty == true ? null : nir?.trim(),
      createdAt: now,
      updatedAt: now,
    );

    if (referringPractitionerId == null) {
      throw const CompanionAccessException('Sélectionnez un kiné référent.');
    }
    await db.transaction((txn) async {
      await txn.insert('patients', patient.toMap());
      await PatientAccessService.assignNewPatient(txn, patient.patientId, referringPractitionerId);
      if (vitaleIdentity != null && vitaleReadAt != null) {
        await PatientQualificationService.recordVitaleInTransaction(txn,
          patientId: patient.patientId, identity: vitaleIdentity, readAt: vitaleReadAt);
      }
    });

    return patient;
  });

  Future<List<Patient>> getPatients() => _getListedPatients();

  Future<void> archivePatient(String patientId) => DocumentActivityCoordinator.shared.activity(() async {
    final db = await DatabaseService.database;

    await db.update(
      'patients',
      {
        'archived_at': DateTime.now().millisecondsSinceEpoch,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'patient_id = ?',
      whereArgs: [patientId],
    );
  });

  Future<void> insertPatient(Patient patient, {required String referringPractitionerId}) => DocumentActivityCoordinator.shared.activity(() async {
    final db = await DatabaseService.database;
    await db.transaction((txn) async {
      await txn.insert('patients', patient.toMap());
      await PatientAccessService.assignNewPatient(txn, patient.patientId, referringPractitionerId);
    });
  });

  Future<void> updatePatient(Patient patient) => DocumentActivityCoordinator.shared.activity(() async {
    final db = await DatabaseService.database;

    await db.transaction((txn) async {
      final existing = await txn.query('patients', where: 'patient_id = ?',
          whereArgs: [patient.patientId]);
      if (existing.length != 1) throw StateError('Fiche patient indisponible.');
      await PatientQualificationService.synchronizePatientEdit(
          txn, existing.single, patient.toMap());
      await txn.update('patients', patient.toMap(),
          where: 'patient_id = ?', whereArgs: [patient.patientId]);
    });
  });

  Future<List<Patient>> getArchivedPatients() =>
      _getListedPatients(archived: true);

  Future<void> restorePatient(String patientId) => DocumentActivityCoordinator.shared.activity(() async {
    final db = await DatabaseService.database;

    await db.update(
      'patients',
      {
        'archived_at': null,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'patient_id = ?',
      whereArgs: [patientId],
    );
  });

  Future<Patient?> getPatientById(String patientId) async {
    final db = await DatabaseService.database;

    final rows = await db.query(
      'patients',
      where: 'patient_id = ?',
      whereArgs: [patientId],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return Patient.fromMap(rows.first);
  }

  // Le patient possède un nir
  Future<Patient?> getPatientByNir(String nir) async {
    final normalizedNir = nir.trim();

    if (normalizedNir.isEmpty) {
      return null;
    }

    final db = await DatabaseService.database;

    final rows = await db.query(
      'patients',
      where: '''
      archived_at IS NULL
      AND nir = ?
    ''',
      whereArgs: [normalizedNir],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return Patient.fromMap(rows.first);
  }

  // Recherche un patient archivé par NIR.
  Future<Patient?> getArchivedPatientByNir(String nir) async {
    final normalizedNir = nir.trim();

    if (normalizedNir.isEmpty) {
      return null;
    }

    final db = await DatabaseService.database;

    final rows = await db.query(
      'patients',
      where: '''
      archived_at IS NOT NULL
      AND nir = ?
    ''',
      whereArgs: [normalizedNir],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return Patient.fromMap(rows.first);
  }

  // pas de nir recherche par identité
  Future<List<Patient>> findPatientsByIdentity({
    required String lastName,
    required String firstName,
    required String birthDate,
  }) async {
    final normalizedLastName = normalizeIdentityName(lastName);
    final normalizedFirstName = normalizeIdentityName(firstName);
    final normalizedBirthDate = birthDate.trim();

    if (normalizedLastName.isEmpty ||
        normalizedFirstName.isEmpty ||
        normalizedBirthDate.isEmpty) {
      return [];
    }

    final db = await DatabaseService.database;

    final rows = await db.query(
      'patients',
      where: '''
      archived_at IS NULL
      AND birth_date = ?
    ''',
      whereArgs: [
        normalizedBirthDate,
      ],
      orderBy: 'last_name COLLATE NOCASE, first_name COLLATE NOCASE',
    );

    return rows.map(Patient.fromMap).where((patient) {
      return normalizeIdentityName(patient.lastName) == normalizedLastName &&
          normalizeIdentityName(patient.firstName) == normalizedFirstName;
    }).toList();
  }

  // Recherche des patients archivés par nom, prénom et date de naissance.
  Future<List<Patient>> findArchivedPatientsByIdentity({
    required String lastName,
    required String firstName,
    required String birthDate,
  }) async {
    final normalizedLastName = normalizeIdentityName(lastName);
    final normalizedFirstName = normalizeIdentityName(firstName);
    final normalizedBirthDate = birthDate.trim();

    if (normalizedLastName.isEmpty ||
        normalizedFirstName.isEmpty ||
        normalizedBirthDate.isEmpty) {
      return [];
    }

    final db = await DatabaseService.database;

    final rows = await db.query(
      'patients',
      where: '''
      archived_at IS NOT NULL
      AND birth_date = ?
    ''',
      whereArgs: [
        normalizedBirthDate,
      ],
      orderBy: 'archived_at DESC',
    );

    return rows.map(Patient.fromMap).where((patient) {
      return normalizeIdentityName(patient.lastName) == normalizedLastName &&
          normalizeIdentityName(patient.firstName) == normalizedFirstName;
    }).toList();
  }

  // permet de rattacher un nir à un patient créé manuellement
  Future<void> attachNirToPatient({
    required String patientId,
    required String nir,
    VitaleIdentity? vitaleIdentity,
    DateTime? vitaleReadAt,
  }) => DocumentActivityCoordinator.shared.activity(() async {
    final normalizedNir = nir.trim();

    if (normalizedNir.isEmpty) {
      return;
    }

    final db = await DatabaseService.database;

    await db.transaction((txn) async {
      await txn.update('patients', {
        'nir': normalizedNir,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      }, where: 'patient_id = ?', whereArgs: [patientId]);
      if (vitaleIdentity != null && vitaleReadAt != null) {
        await PatientQualificationService.recordVitaleInTransaction(txn,
          patientId: patientId, identity: vitaleIdentity, readAt: vitaleReadAt);
      }
    });
  });

}
