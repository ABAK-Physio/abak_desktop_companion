import '../companion_access/exception_journal_screen.dart';
import '../companion_access/administrative_access_checks.dart';
import '../companion_access/patient_access_boundary.dart';
import '../dmp_setup/dmp_setup_tile.dart';
import '../dmp_dv1_access/access_screen.dart';
import '../dmp_piece_isolated/piece_screen.dart';
import '../dmp_pdf_cda_unified/unified_screen.dart';
import '../dmp_identity_isolated/identity_screen.dart';
import '../dmp_pdf_cda_isolated/native_archive_screen.dart';
import '../dmp_pdf_isolated/pdf_demo_screen.dart';
import '../dmp_integration/dossier_demo_screen.dart';
import '../dmp_automation/automation_screen.dart';
import '../dmp_minors/minors_screen.dart';
import '../dmp_resources/resources_screen.dart';
import '../dmp_webps/webps_screen.dart';
import '../dmp_transfer/transfer_screen.dart';
import '../dmp_td02/td02_screen.dart';
import '../cps/cps_access_screen.dart';
import '../kobus/kobus_screen.dart';
import '../organization/cabinet_practice_screen.dart';
import 'dart:io';
import '../../generated/l10n.dart';
import 'package:flutter/material.dart';
import 'package:abak_shared/abak_shared.dart';

import '../../core/settings/exchange_directory_service.dart';
import '../local_exchange/services/airdrop_import_watcher.dart';
import 'package:abak_vitale/abak_vitale.dart';
import '../import_export/abak_import_launcher.dart';
import '../maintenance/backup_history_screen.dart';
import '../maintenance/services/local_database_reset_service.dart';
import '../import_export/import_resolution_assistant_screen.dart';

import '../../core/expert/expert_context_info.dart';
import '../../core/expert/expert_info_button.dart';
import '../../core/settings/application_settings_service.dart';
import '../maintenance/services/user_data_export_service.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.onAccessCancelled});
  final VoidCallback? onAccessCancelled;

  @override
  Widget build(BuildContext context) => PatientAccessScope.administrative(
    key: const ValueKey('SettingsScreen'), section: 'Assistance', onCancel: onAccessCancelled,
    builder: (_) => _SettingsScreenContent());
}
class _SettingsScreenContent extends StatefulWidget {
  const _SettingsScreenContent();

  @override
  State<_SettingsScreenContent> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<_SettingsScreenContent> {
  ExpertContextInfo _expertInfo(S s) {
    return ExpertContextInfo(
      contextName: s.settings_contextName,
      sourceFile: 'lib/features/settings/settings_screen.dart',
      arbPrefix: 'settings',
      comment: s.settings_contextComment,
    );
  }

  final ApplicationSettingsService _applicationSettingsService =
      const ApplicationSettingsService();

  bool _expertModeEnabled = false;

  final ExchangeDirectoryService _exchangeDirectoryService =
      ExchangeDirectoryService();

  String? _exchangeDirectoryPath;
  bool _isLoading = true;
  bool _directoryBusy = false;
  String? _directoryError;

  @override
  void initState() {
    super.initState();
    _loadExpertMode();
    _loadExchangeDirectory();
  }

  Future<void> _loadExpertMode() async {
    final expertModeEnabled = await _applicationSettingsService
        .isExpertModeEnabled();

    if (!mounted) return;

    setState(() {
      _expertModeEnabled = expertModeEnabled;
    });
  }

  Future<void> _loadExchangeDirectory() async {
    try {
      // Afficher le choix conservé même si le dossier est inaccessible.
      final savedPath = await _exchangeDirectoryService.getSavedDirectoryPath();
      final path = savedPath != null && savedPath.isNotEmpty
          ? savedPath
          : await _exchangeDirectoryService.getExchangeDirectoryPathLabel();
      if (!mounted) return;
      setState(() {
        _exchangeDirectoryPath = path;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _directoryError =
            'Impossible de lire la configuration du dossier d’échange.';
      });
    }
  }

  void _showDirectoryMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _directoryOperation(Future<void> Function() action) async {
    if (_directoryBusy) return;
    setState(() {
      _directoryBusy = true;
      _directoryError = null;
    });
    try {
      await action();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _directoryError =
            'Impossible d’accéder au dossier ou de mémoriser ce choix. '
            'Vérifiez sa disponibilité et autorisez-le à nouveau avec Modifier.';
      });
    } finally {
      if (mounted) setState(() => _directoryBusy = false);
    }
  }

  Future<void> _chooseExchangeDirectory() => _directoryOperation(() async {
    final selectedPath = await _exchangeDirectoryService.chooseDirectory();
    if (selectedPath == null) return;

    // Relancer le service même si l’utilisateur a quitté cet écran entre-temps.
    await AirDropImportWatcher.instance.restart();
    await _loadExchangeDirectory();
    if (AirDropImportWatcher.instance.accessProblem.value == null) {
      _showDirectoryMessage('Dossier d’échange autorisé. Surveillance active.');
    }
  });

  Future<void> _resetExchangeDirectory() => _directoryOperation(() async {
    await _exchangeDirectoryService.resetDirectory();
    await AirDropImportWatcher.instance.restart();
    await _loadExchangeDirectory();
    if (AirDropImportWatcher.instance.accessProblem.value == null) {
      _showDirectoryMessage(
        'Dossier d’échange réinitialisé. Surveillance active.',
      );
    }
  });

  Future<void> _retryExchangeDirectory() => _directoryOperation(() async {
    await AirDropImportWatcher.instance.restart();
    await _loadExchangeDirectory();
    if (AirDropImportWatcher.instance.accessProblem.value == null) {
      _showDirectoryMessage('Accès rétabli. Surveillance active.');
    }
  });

  Future<void> _openExchangeDirectory() => _directoryOperation(() async {
    final access = await _exchangeDirectoryService.acquireExchangeDirectory();
    try {
      final path = access.directory.path;
      final ProcessResult result;
      if (Platform.isWindows) {
        result = await Process.run('explorer', [path]);
      } else if (Platform.isMacOS) {
        result = await Process.run('open', [path]);
      } else if (Platform.isLinux) {
        result = await Process.run('xdg-open', [path]);
      } else {
        throw UnsupportedError('Ouverture du dossier non prise en charge.');
      }
      // Explorer peut renvoyer un code non nul alors que sa fenêtre est ouverte.
      if (!Platform.isWindows && result.exitCode != 0) {
        throw StateError('Impossible d’ouvrir le dossier.');
      }
      _showDirectoryMessage('Ouverture du dossier d’échange');
    } finally {
      await access.release();
    }
  });

  Future<void> _importAbakFile() async {
    await AbakImportLauncher.importArchiveFromPicker(context);
  }

  void _openBackupHistory() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const BackupHistoryScreen()));
  }

  Future<void> _resetLocalDatabase() async {
    if (!await allowDatabaseReplacement(context) || !mounted) return;
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final firstConfirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(s.settings_resetDatabaseTitle),
          content: Text(s.settings_resetDatabaseWarning),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(s.settings_cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(s.settings_continue),
            ),
          ],
        );
      },
    );

    if (firstConfirm != true || !mounted) return;

    final controller = TextEditingController();

    final secondConfirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(s.settings_confirmationRequired),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.settings_typeResetConfirmation),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: s.settings_resetKeyword,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(s.settings_cancel),
            ),
            FilledButton(
              onPressed: () {
                final valid = controller.text.trim().toUpperCase() == 'RESET';

                Navigator.of(dialogContext).pop(valid);
              },
              child: Text(s.settings_reset),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (secondConfirm != true) {
      if (!mounted) return;

      messenger.showSnackBar(
        SnackBar(content: Text(s.settings_invalidConfirmation)),
      );
      return;
    }

    if (!mounted || !await allowDatabaseReplacement(context) || !mounted) return;
    final result = await LocalDatabaseResetService().resetDatabase(
      databaseNotFoundMessage: s.localDatabaseBackup_databaseNotFound,
      chooseBackupFolderTitle: s.localDatabaseBackup_chooseBackupFolder,
      backupCancelledMessage: s.localDatabaseBackup_cancelled,
      backupFailedMessage: (error) =>
          '${s.localDatabaseReset_backupFailed} : $error',
    );

    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          result.success
              ? s.settings_databaseResetSuccess
              : s.settings_databaseResetError(result.error ?? ''),
        ),
      ),
    );
    if (result.success) endSessionAfterDatabaseReplacement();
  }

  void _openImportResolutionAssistant() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const ImportResolutionAssistantScreen(),
      ),
    );
  }

  Future<void> _exportUserData() async {
    final s = S.of(context);
    var includeArchived = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(s.settings_exportMyData),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.settings_exportDataDescription),
                  const SizedBox(height: 16),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: includeArchived,
                    title: Text(s.settings_exportIncludeArchivedPatients),
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (value) {
                      setState(() {
                        includeArchived = value ?? false;
                      });
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(s.settings_exportCancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text(s.settings_exportAction),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final result = await UserDataExportService().export(
      includeArchivedPatients: includeArchived,
      chooseDestinationTitle: s.settings_exportChooseDestination,
      cancelledMessage: s.settings_exportCancelled,
      patientLastNameLabel: s.settings_exportPatientLastName,
      patientFirstNameLabel: s.settings_exportPatientFirstName,
      patientBirthDateLabel: s.settings_exportPatientBirthDate,
      patientSexLabel: s.settings_exportPatientSex,
      patientMaleLabel: s.settings_exportPatientMale,
      patientFemaleLabel: s.settings_exportPatientFemale,
      patientUnknownLabel: s.settings_exportPatientUnknown,
      patientUnknownFemaleLabel: s.settings_exportPatientUnknownFemale,
    );

    if (!mounted) return;

    if (!result.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.error ?? s.settings_exportFailed)),
      );
      return;
    }

    final message = result.errorCount == 0
        ? s.settings_exportCompleted(result.patientCount, result.fileCount)
        : s.settings_exportCompletedWithErrors(
            result.errorCount,
            result.patientCount,
            result.fileCount,
          );

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Center(
      child: SizedBox(
        width: 650,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.settings_title,
                        style: TextStyle(fontSize: 24),
                      ),
                    ),
                    ContextHelpButton(
                      technicalInformationLabel: S.of(context).g_helpTooltip,
                      title: s.settings_title,
                      content: s.settings_help,
                    ),
                    if (_expertModeEnabled)
                      ExpertInfoButton(info: _expertInfo(s)),
                  ],
                ),
                const SizedBox(height: 16),

                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(s.settings_assistanceWarning),
                  ),
                ),

                const SizedBox(height: 16),

                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    s.settings_configuration,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 8),

                const DmpSetupTile(),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.groups_outlined),
                    title: const Text('Cabinet et rattachements des kinés'),
                    subtitle: const Text('Entité juridique, paramètres communs et exercice des praticiens.'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const CabinetPracticeScreen()),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.badge_outlined),
                    title: const Text('Recette DMP — accès réel DV1 sans dépôt'),
                    subtitle: const Text('CPS titulaire ou remplaçant, patient fictif CNDA et preuves TD0.2.'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const Dv1AccessScreen(),
                    )),
                  ),
                ),
                Card(
                  child: ListTile(
                    title: const Text('DMP — pièce PDF et identité simulées'),
                    subtitle: const Text(
                      'Pièce synthétique, revue versionnée et stockage isolé.',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PieceScreen()),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    title: const Text('DMP — identité qualifiée simulée'),
                    subtitle: const Text(
                      'Identité synthétique, confirmation versionnée et contrôles locaux.',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const IdentityScreen()),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.link),
                    title: const Text('DMP — parcours PDF/A et CDA isolé'),
                    subtitle: const Text(
                      'PDF validé, contrôles natifs et persistance isolée',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const UnifiedScreen(),
                      ),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.fact_check_outlined),
                    title: const Text('DMP — contrôles PDF/A et CDA isolés'),
                    subtitle: const Text(
                      'Résultats natifs archivés et stockage isolé',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const NativeArchiveScreen(),
                      ),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.picture_as_pdf_outlined),
                    title: const Text('DMP — PDF final simulé'),
                    subtitle: const Text(
                      'Aperçu, validation et retenue en stockage isolé',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PdfDemoScreen(),
                      ),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.storage_outlined),
                    title: const Text('DMP — dossier et stockage simulés'),
                    subtitle: const Text(
                      'Dossier fictif, validation et persistance isolées',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const DossierDemoScreen(),
                      ),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.playlist_add_check),
                    title: const Text('DMP — automatisation simulée'),
                    subtitle: const Text(
                      'Validation médicale, retenue et 42 scénarios locaux',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AutomationScreen(),
                      ),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: const Text(
                      'DMP — mineurs et connexion secrète simulés',
                    ),
                    subtitle: const Text(
                      '23 scénarios locaux et documents fictifs',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const MinorsScreen(),
                      ),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.sync),
                    title: const Text(
                      'DMP — paramètres et nomenclatures simulés',
                    ),
                    subtitle: const Text(
                      'Suivi et mise à jour périodique hors réseau',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ResourcesScreen(),
                      ),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.fact_check_outlined),
                    title: const Text('DMP — simulations TD0.2'),
                    subtitle: const Text(
                      'Vérifier les états et les actions, sans connexion',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const Td02Screen(),
                      ),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.security_outlined),
                    title: const Text('DMP — simulations TLS et dépôt'),
                    subtitle: const Text(
                      'Vérifier les erreurs et les blocages, sans connexion',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const TransferScreen(),
                      ),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.web_outlined),
                    title: const Text('DMP — accès Web-PS simulé'),
                    subtitle: const Text('Préparer TD0.9 sans navigateur réel'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const WebPsScreen(),
                      ),
                    ),
                  ),
                ),
                if (Platform.isMacOS)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.badge_outlined),
                      title: const Text('Carte CPS'),
                      subtitle: const Text(
                        'Lire votre identité et vos situations d’exercice',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CpsAccessScreen(),
                        ),
                      ),
                    ),
                  ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.folder_open),
                    title: Text(s.settings_exchangeDirectory),
                    subtitle: Text(
                      _isLoading
                          ? s.settings_loading
                          : (_exchangeDirectoryPath ??
                                s.settings_noDirectoryDefined),
                    ),
                    trailing: Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _directoryBusy
                              ? null
                              : _openExchangeDirectory,
                          icon: const Icon(Icons.open_in_new),
                          label: Text(s.settings_open),
                        ),
                        OutlinedButton(
                          onPressed: _directoryBusy
                              ? null
                              : _chooseExchangeDirectory,
                          child: Text(s.settings_edit),
                        ),
                        IconButton(
                          tooltip: s.settings_resetTooltip,
                          onPressed: _directoryBusy
                              ? null
                              : _resetExchangeDirectory,
                          icon: const Icon(Icons.restart_alt),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                if (_directoryBusy) const LinearProgressIndicator(),
                if (_directoryError != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      _directoryError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ValueListenableBuilder<String?>(
                  valueListenable: AirDropImportWatcher.instance.accessProblem,
                  builder: (context, problem, child) {
                    if (problem == null) return const SizedBox.shrink();
                    return Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(problem),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                TextButton(
                                  onPressed: _directoryBusy
                                      ? null
                                      : _chooseExchangeDirectory,
                                  child: const Text('Autoriser un dossier'),
                                ),
                                TextButton(
                                  onPressed: _directoryBusy
                                      ? null
                                      : _retryExchangeDirectory,
                                  child: const Text('Réessayer'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),

                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    s.settings_diagnostic,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 8),

                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.credit_card),
                    label: Text(s.settings_vitaleDiagnostic),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => VitaleDiagnosticScreen(
                            readerConfigurationLabels: {
                              'title': s.vitaleReaders_title,
                              'explanation': s.vitaleReaders_explanation,
                              'mode': s.vitaleReaders_mode,
                              'alternating': s.vitaleReaders_alternating,
                              'simultaneous': s.vitaleReaders_simultaneous,
                              'commonReader': s.vitaleReaders_commonReader,
                              'vitaleReader': s.vitaleReaders_vitaleReader,
                              'cpsReader': s.vitaleReaders_cpsReader,
                              'refresh': s.vitaleReaders_refresh,
                              'save': s.vitaleReaders_save,
                              'saved': s.vitaleReaders_saved,
                              'pending': s.vitaleReaders_pending,
                              'noReaders': s.vitaleReaders_noReaders,
                              'absent': s.vitaleReaders_absent,
                              'missing': s.vitaleReaders_missing,
                              'busy': s.vitaleReaders_busy,
                              'distinct': s.vitaleReaders_distinct,
                              'invalid': s.vitaleReaders_invalid,
                              'corrupt': s.vitaleReaders_corrupt,
                              'loadFailed': s.vitaleReaders_loadFailed,
                              'saveFailed': s.vitaleReaders_saveFailed,
                            },
                            helpAction: ContextHelpButton(
                              technicalInformationLabel: S
                                  .of(context)
                                  .g_helpTooltip,
                              title: S.of(context).settings_vitaleDiagnostic,
                              content: S.of(context).vitaleDiagnostic_help,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 16),

                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    s.settings_maintenance,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 8),

                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _openImportResolutionAssistant,
                      icon: const Icon(Icons.assistant_outlined),
                      label: Text(s.settings_resolveImportProblem),
                    ),
                    OutlinedButton.icon(
                      onPressed: _importAbakFile,
                      icon: const Icon(Icons.file_upload_outlined),
                      label: Text(s.settings_importAbakFile),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const KobusScreen()),
                      ),
                      icon: const Icon(Icons.archive_outlined),
                      label: Text(s.kobus_title),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openBackupHistory,
                      icon: const Icon(Icons.folder_copy_outlined),
                      label: Text(s.settings_manageBackups),
                    ),
                    OutlinedButton.icon(
                      onPressed: _exportUserData,
                      icon: const Icon(Icons.archive_outlined),
                      label: Text(s.settings_exportMyData),
                    ),
                    OutlinedButton.icon(
                      onPressed: _resetLocalDatabase,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      icon: const Icon(Icons.restart_alt_outlined),
                      label: Text(s.settings_resetDatabase),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Card(child: ListTile(
                  leading: const Icon(Icons.history_outlined),
                  title: const Text('Journal des accès dérogatoires'),
                  subtitle: const Text('Consultation réservée aux administrateurs'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const ExceptionJournalScreen())),
                )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
