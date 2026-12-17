import 'package:abak_desktop_companion/features/patients/widgets/patient_identity_history_list.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> showHistory(
    WidgetTester tester, {
    required int count,
    ValueChanged<int>? onExport,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(1024, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(platform: TargetPlatform.windows),
      // The history widget supplies its own scrollbar. Do not add a desktop
      // scrollbar around the enclosing page in this focused widget test.
      scrollBehavior: const MaterialScrollBehavior().copyWith(scrollbars: false),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: ListView(
          children: [
            const Text('Historique de l’identité'),
            Padding(
              padding: const EdgeInsets.all(20),
              child: PatientIdentityHistoryList(children: [
                for (var index = 0; index < count; index++)
                  ListTile(
                    key: ValueKey('event-$index'),
                    title: Text('Échange XML INSi conservé — événement ${index + 1}'),
                    subtitle: const Text('14/12/2026 à 16:34:40'),
                    trailing: IconButton(
                      key: ValueKey('export-$index'),
                      tooltip: 'Exporter les échanges XML INSi',
                      icon: const Icon(Icons.download),
                      onPressed: () => onExport?.call(index),
                    ),
                  ),
              ]),
            ),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Finder historyList() => find.descendant(
        of: find.byType(PatientIdentityHistoryList),
        matching: find.byType(ListView),
      );

  testWidgets('mouse wheel reaches the twentieth event and its export', (tester) async {
    int? exported;
    await showHistory(tester, count: 20, onExport: (index) => exported = index);
    expect(find.text('20 événements affichés pour ce patient (20 au maximum).'), findsOneWidget);

    await tester.sendEventToBinding(PointerScrollEvent(
      position: tester.getCenter(historyList()),
      scrollDelta: const Offset(0, 10000),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('export-19')));
    expect(exported, 19);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrollbar can be dragged on a small window with large text', (tester) async {
    int? exported;
    await showHistory(tester, count: 20, textScale: 1.5,
        onExport: (index) => exported = index);
    final scrollbarFinder = find.descendant(
      of: find.byType(PatientIdentityHistoryList),
      matching: find.byType(Scrollbar),
    );
    final scrollbar = tester.widget<Scrollbar>(scrollbarFinder);
    final position = scrollbar.controller!.position;
    expect(position.maxScrollExtent, greaterThan(0));
    final trackRect = tester.getRect(scrollbarFinder);
    // Windows paints an 8px thumb with a 2px right margin: its centre is 6px
    // from the edge. Hover first, then move in separate frames so the drag
    // recognizer starts before we pull the thumb to the end of its track.
    final start = Offset(trackRect.right - 6, trackRect.top + 10);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(start);
    await tester.pumpAndSettle();
    await mouse.down(start);
    await tester.pump();
    await mouse.moveTo(start + const Offset(0, 20));
    await tester.pump();
    await mouse.moveTo(Offset(start.dx, trackRect.bottom + 40));
    await tester.pump();
    await mouse.up();
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect(position.pixels, closeTo(position.maxScrollExtent, 1));
    expect(find.byKey(const ValueKey('export-19')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('export-19')));
    expect(exported, 19);
    expect(tester.takeException(), isNull);
  });

  testWidgets('three available events are not presented as twenty', (tester) async {
    await showHistory(tester, count: 3);
    expect(find.text('3 événements affichés pour ce patient (20 au maximum).'), findsOneWidget);
    expect(find.byType(ListTile), findsNWidgets(3));
    expect(find.text('Les événements plus anciens restent conservés.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty history has no unattached scrollbar', (tester) async {
    await showHistory(tester, count: 0);
    expect(find.text('Aucun événement enregistré pour ce patient.'), findsOneWidget);
    expect(find.byType(Scrollbar), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
