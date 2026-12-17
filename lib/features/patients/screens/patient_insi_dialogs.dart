import 'package:flutter/material.dart';
import '../services/patient_insi_retrieval_service.dart';
import '../services/patient_fr_insi_ws_ins2_request_builder.dart';
import '../services/patient_insi_given_names_search.dart';

class PatientInsiConfigurationDialog extends StatefulWidget {
  const PatientInsiConfigurationDialog({
    super.key,
    required this.initial,
    required this.professionals,
  });
  final Map<String, String> initial;
  final List<Map<String, String>> professionals;
  @override
  State<PatientInsiConfigurationDialog> createState() => _ConfigurationState();
}

class _ConfigurationState extends State<PatientInsiConfigurationDialog> {
  static const labels = {
    'authorization': 'Numéro d’autorisation INSi de test — CNDA',
    'professional': 'Identifiant national du kiné — porté par sa CPS',
    'billing': 'Identifiant Assurance maladie de facturation du kiné',
    'sector': 'Secteur d’activité — code SAxx',
  };
  late final fields = {
    for (final key in labels.keys)
      key: TextEditingController(text: widget.initial[key] ?? ''),
  };
  String? error;
  bool busy = false;
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await PatientInsiRetrievalService().saveConfiguration({
        for (final entry in fields.entries) entry.key: entry.value.text.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is StateError
              ? e.message.toString()
              : 'Configuration non enregistrée. Vos saisies sont conservées.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Configuration INSi — serveur de test'),
    content: SizedBox(
      width: 600,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'À renseigner une fois pour le kiné utilisant sa CPS de test. '
              'L’autorisation est celle fournie pour INSi, distincte de celle du DMP. '
              'Aucun appel ni lecture de carte lors de cet enregistrement.',
            ),
            const SizedBox(height: 16),
            if (widget.professionals.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                decoration: const InputDecoration(
                  labelText: 'Kiné enregistré — préremplissage',
                ),
                items: [
                  for (final p in widget.professionals)
                    DropdownMenuItem(
                      value: p['professional'],
                      child: Text(p['name']!),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (id) {
                        if (id == null) return;
                        final p = widget.professionals.singleWhere(
                          (p) => p['professional'] == id,
                        );
                        setState(() {
                          if (fields['professional']!.text != id) {
                            fields['billing']!.clear();
                          }
                          fields['professional']!.text = id;
                          fields['sector']!.text = p['sector'] ?? '';
                        });
                      },
              ),
              const SizedBox(height: 16),
            ],
            for (final entry in labels.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: TextField(
                  controller: fields[entry.key],
                  enabled: !busy,
                  decoration: InputDecoration(
                    labelText: entry.value,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context, false),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: busy ? null : save,
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

/// Explicit Vitale step, before reading the card or requesting the CPS PIN.
class PatientInsiVitaleReadDialog extends StatelessWidget {
  const PatientInsiVitaleReadDialog({
    super.key, required this.patient, this.isFictitiousTest = false,
  });
  final String patient;
  final bool isFictitiousTest;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Étape 1 — Lire la carte Vitale'),
    content: SizedBox(
      width: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Patient : $patient'),
          if (isFictitiousTest)
            const Text('Patient fictif CNDA — carte Vitale de test uniquement.'),
          const SizedBox(height: 12),
          const Text(
            'Insérez la carte Vitale du patient. Sa lecture sera comparée au '
            'bénéficiaire enregistré dans cette fiche. '
            'Vous pourrez ensuite la remplacer par la CPS du kiné. '
            'Aucun appel INSi à cette étape.',
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Lire la carte Vitale'),
      ),
    ],
  );
}

class PatientInsiPinDialog extends StatefulWidget {
  const PatientInsiPinDialog({super.key, required this.patient, this.withVitale = true, this.isFictitiousTest = false, this.maxTraitAttempts, this.vitaleNames, this.simulateCr01 = false, this.traitsSimulationNotice, this.refineWithBirthPlace = false});
  final String patient;
  final List<String?>? vitaleNames;
  final bool simulateCr01;
  final String? traitsSimulationNotice;
  final int? maxTraitAttempts;
  final bool refineWithBirthPlace;
  final bool withVitale;
  final bool isFictitiousTest;
  @override
  State<PatientInsiPinDialog> createState() => _PinState();
}

class _PinState extends State<PatientInsiPinDialog> {
  final pin = TextEditingController();
  @override
  void dispose() {
    pin.clear();
    pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.withVitale
        ? 'Étape 2 — Insérer la CPS'
        : 'Récupérer l’INS — serveur de test'),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Patient : ${widget.patient}'),
          if (widget.traitsSimulationNotice != null)
            Text(widget.traitsSimulationNotice!),
          if (widget.simulateCr01)
            const Text('Simulation CNDA 1.07 — la réponse officielle REP_CR01.xml sera injectée pour chaque requête construite. Aucun appel réseau.'),
          if (widget.vitaleNames != null) ...[
            Text('Première recherche : nom patronymique ${widget.vitaleNames!.first ?? 'absent en carte'}.'),
            if (widget.vitaleNames!.length > 1)
              Text('Si aucun résultat unique n’est trouvé, une seconde recherche utilisera le nom usuel ${widget.vitaleNames!.last}. Arrêt sur erreur technique ; deux recherches maximum.')
            else
              const Text('Une seule recherche : aucun nom usuel différent disponible en carte.'),
          ],
          if (widget.maxTraitAttempts != null)
            Text('Jusqu’à ${widget.maxTraitAttempts} appel(s) INSi : chaque prénom dans l’ordre, puis tous ensemble si nécessaire. Arrêt dès qu’un résultat unique est trouvé.'),
          if (widget.refineWithBirthPlace)
            const Text('La recherche commence sans lieu de naissance. Si plusieurs identités restent possibles, elle reprend avec le code INSEE saisi. Chaque échange est conservé dans l’historique.'),
          if (widget.isFictitiousTest && widget.traitsSimulationNotice == null)
            const Text('Patient fictif CNDA — appel au serveur INSi de test. La réponse sera conservée sans rattachement ni qualification.'),
          const SizedBox(height: 12),
          Text(
            '${widget.withVitale
                ? 'La carte Vitale a été lue et contrôlée. Insérez maintenant la CPS de test du kiné configuré. '
                  'Avec un lecteur à un seul emplacement, remplacez la carte Vitale par la CPS. '
                  'Gardez la CPS insérée et saisissez son PIN. '
                  'Si la carte Vitale reste également insérée, une lecture expirée sera '
                  'renouvelée automatiquement avant l’envoi. '
                  'Avec un seul emplacement, terminez cette étape dans les deux minutes '
                  'suivant la lecture Vitale. '
                : 'Recherche par traits saisis, sans lecture de carte Vitale. Utilisez la CPS de test du kiné configuré. '}'
            '${widget.traitsSimulationNotice == null
                ? 'Cette action authentifie le kiné et transmet les données du bénéficiaire à INSi. '
                : 'Cette action authentifie le kiné et signe les requêtes selon le scénario indiqué ci-dessus. '}'
            'Aucun dépôt DMP. Le PIN n’est pas enregistré.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: pin,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'PIN de la CPS'),
            onChanged: (_) => setState(() {}),
          ),
        ],
      )),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: RegExp(r'^[0-9]{1,16}$').hasMatch(pin.text)
            ? () => Navigator.pop(context, pin.text)
            : null,
        child: Text(widget.traitsSimulationNotice != null ? 'Lancer le scénario CNDA'
            : widget.simulateCr01 ? 'Simuler la recherche' : 'Interroger INSi'),
      ),
    ],
  );
}


/// A single explicitly reviewed WS_INS2 attempt. Compound given names stay intact.
class PatientInsiTraitsDialog extends StatefulWidget {
  const PatientInsiTraitsDialog({super.key, required this.initial, this.isFictitiousTest = false});
  final Map<String, String> initial;
  final bool isFictitiousTest;

  @override
  State<PatientInsiTraitsDialog> createState() => _TraitsState();
}

class _TraitsState extends State<PatientInsiTraitsDialog> {
  static const labels = {
    'name': 'Nom de naissance',
    'first': 'Prénoms : un prénom par ligne (composés conservés)',
    'sex': 'Sexe : M ou F',
    'date': 'Date de naissance : AAAA-MM-JJ',
    'place': 'Code INSEE du lieu de naissance (facultatif)',
  };
  late final fields = {
    for (final key in labels.keys)
      key: TextEditingController(text: widget.initial[key] ?? ''),
  };
  String? error;

  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  void confirm() {
    final values = {for (final entry in fields.entries) entry.key: entry.value.text.trim()};
    try {
      final names = values['first']!.split(RegExp(r'\r?\n'));
      // Keep field validation order consistent with the single-name form.
      const PatientFrInsiWsIns2RequestBuilder().buildBody(
        birthLastName: values['name'], firstNames: [names.first],
        sexCode: values['sex'], birthDate: values['date'], birthPlaceCode: values['place'],
      );
      for (final firstName in PatientInsiGivenNamesSearch.plan(names)) {
        const PatientFrInsiWsIns2RequestBuilder().buildBody(
          birthLastName: values['name'], firstNames: [firstName],
          sexCode: values['sex'], birthDate: values['date'], birthPlaceCode: values['place'],
        );
      }
      Navigator.pop(context, values);
    } on ArgumentError catch (e) {
      setState(() => error = e.message.toString());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rechercher l’INS par traits — serveur de test'),
    content: SizedBox(
      width: 600,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.isFictitiousTest)
              const Text('Patient fictif CNDA — recherche sur le serveur INSi de test, sans rattachement de l’INS ni qualification.'),
            const Text(
              'Vérifiez les traits avant de continuer. Saisissez un prénom par ligne, '
              'dans l’ordre souhaité ; conservez les espaces et tirets d’un prénom composé. '
              'La recherche essaie chaque prénom puis tous ensemble si nécessaire, '
              'et s’arrête dès qu’un résultat unique est trouvé. '
              'Le code INSEE n’est pas transmis en première intention. '
              'S’il est renseigné et que plusieurs identités restent possibles, '
              'la recherche reprend avec ce code. '
              'Aucun appel lors de la validation de ce formulaire.',
            ),
            for (final entry in labels.entries)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(controller: fields[entry.key],
                  minLines: entry.key == 'first' ? 2 : 1,
                  maxLines: entry.key == 'first' ? 5 : 1,
                  keyboardType: entry.key == 'first' ? TextInputType.multiline : TextInputType.text,
                  decoration: InputDecoration(labelText: entry.value)),
              ),
            if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
      FilledButton(onPressed: confirm, child: const Text('Continuer vers la CPS')),
    ],
  );
}
