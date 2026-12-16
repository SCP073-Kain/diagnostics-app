import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/widgets/faults_section.dart';

Widget _app(Widget body) => MaterialApp(home: Scaffold(body: body));

Widget _section({
  String countLabel = '5',
  Widget Function(BuildContext, FaultGroup)? builder,
}) => SingleChildScrollView(
  child: FaultsSection(
    title: 'Faults',
    countLabel: countLabel,
    summary: 'short summary',
    groups: const [
      FaultGroup(
        id: 'a',
        title: 'Group A',
        countLabel: '3',
        rows: [
          FaultRow(title: 'A1'),
          FaultRow(title: 'A2', subtitle: 'A2 subtitle'),
        ],
      ),
      FaultGroup(
        id: 'b',
        title: 'Group B',
        countLabel: '2',
        rows: [FaultRow(title: 'B1')],
      ),
    ],
    groupContentBuilder: builder,
  ),
);

double _sectionHeight(WidgetTester tester) => tester
    .renderObject<RenderBox>(
      find.ancestor(of: find.text('Faults'), matching: find.byType(Card)).first,
    )
    .size
    .height;

double _contentHeight(WidgetTester tester) =>
    tester.getSize(find.byKey(const ValueKey('faults-content-a'))).height;

void main() {
  testWidgets('both levels are collapsed by default', (tester) async {
    await tester.pumpWidget(_app(_section()));

    expect(find.text('Faults'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('short summary'), findsOneWidget);
    // Group content exists in the tree (kept for crossfades) but takes no
    // space: the keyed collapsible area is collapsed.
    expect(_contentHeight(tester), moreOrLessEquals(0, epsilon: 0.5));
  });

  testWidgets('expanding the section reveals collapsed groups only', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_section()));
    final collapsedHeight = _sectionHeight(tester);

    await tester.tap(find.text('Faults'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final withGroups = _sectionHeight(tester);
    // Group headers appeared...
    expect(withGroups, greaterThan(collapsedHeight));
    // ...but their content is still collapsed.
    expect(_contentHeight(tester), moreOrLessEquals(0, epsilon: 0.5));

    // Expanding a group finally reveals its rows.
    await tester.tap(find.text('Group A'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(_sectionHeight(tester), greaterThan(withGroups));
    expect(_contentHeight(tester), greaterThan(0));
  });

  testWidgets('state survives rebuilds and scrolling', (tester) async {
    Widget build({required String countLabel}) => _app(
      ListView.builder(
        itemCount: 20,
        itemBuilder: (context, index) => index == 0
            ? FaultsSection(
                title: 'Faults',
                countLabel: countLabel,
                summary: 'short summary',
                groups: const [
                  FaultGroup(
                    id: 'a',
                    title: 'Group A',
                    countLabel: '3',
                    rows: [FaultRow(title: 'A1')],
                  ),
                ],
              )
            : SizedBox(height: 60, child: Text('filler $index')),
      ),
    );

    await tester.pumpWidget(build(countLabel: '5'));
    await tester.tap(find.text('Faults'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('Group A'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(_contentHeight(tester), greaterThan(0));

    // Scroll away within the cache extent and back: nothing resets.
    await tester.drag(find.text('filler 5'), const Offset(0, -300));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(_contentHeight(tester), greaterThan(0));

    // Rebuild with different props: expansion survives.
    await tester.pumpWidget(build(countLabel: '6'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(_contentHeight(tester), greaterThan(0));
  });

  testWidgets('keys are derived from group ids', (tester) async {
    await tester.pumpWidget(_app(_section()));

    expect(find.byKey(const ValueKey('faults-group-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('faults-group-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('faults-content-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('faults-content-b')), findsOneWidget);
  });

  testWidgets('groupContentBuilder overrides the default row rendering', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(_section(builder: (context, group) => Text('CUSTOM ${group.id}'))),
    );

    await tester.tap(find.text('Faults'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('Group A'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('CUSTOM a'), findsOneWidget);
    expect(find.text('A1'), findsNothing);
  });
}
