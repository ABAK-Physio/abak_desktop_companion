import 'package:flutter/material.dart';

/// Keeps the patient's loaded identity events reachable on a small window.
class PatientIdentityHistoryList extends StatefulWidget {
  final List<Widget> children;

  const PatientIdentityHistoryList({super.key, required this.children});

  @override
  State<PatientIdentityHistoryList> createState() =>
      _PatientIdentityHistoryListState();
}

class _PatientIdentityHistoryListState extends State<PatientIdentityHistoryList> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.children.length;
    if (count == 0) {
      return const Text('Aucun événement enregistré pour ce patient.');
    }
    final maxHeight = (MediaQuery.sizeOf(context).height * 0.45)
        .clamp(120.0, 360.0)
        .toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$count ${count == 1 ? 'événement affiché' : 'événements affichés'} '
          'pour ce patient (20 au maximum).',
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Scrollbar(
            controller: _scrollController,
            thumbVisibility: true,
            trackVisibility: true,
            interactive: true,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
              child: ListView(
                controller: _scrollController,
                primary: false,
                shrinkWrap: true,
                padding: const EdgeInsets.only(right: 20),
                children: widget.children,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Faites défiler cette liste avec la molette ou sa barre de défilement.',
        ),
        if (count == 20)
          const Text('Les événements plus anciens restent conservés.'),
      ],
    );
  }
}
