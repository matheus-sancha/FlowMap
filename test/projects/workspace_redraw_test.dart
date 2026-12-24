import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/documents/presentation/document_menu.dart';
import 'package:flowmap/src/features/projects/application/projects_providers.dart';
import 'package:flowmap/src/features/projects/presentation/project_workspace_screen.dart';
import 'package:flowmap/src/features/resources/application/resources_providers.dart';
import 'package:flowmap/src/features/simulation/application/sim_assembly.dart';
import 'package:flowmap/src/features/simulation/application/simulation_providers.dart';
import 'package:flowmap/src/features/studies/application/studies_providers.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What leaves the workspace standing (DESIGN.md §16.25): the run assembled
/// again, and the project read again.
///
/// Every edit to a flow in the run assembles it again, and the map is under the
/// workspace's own build: were the workspace to watch the run, each edit would
/// redraw the whole screen around the one box that changed.
void main() {
  final assembled = NotifierProvider<_Assembled, SimRunInput>(_Assembled.new);
  final loads = NotifierProvider<_Loads, int>(_Loads.new);

  /// The workspace of a project that is never read a second time: once [loads]
  /// moves, it is loading for good.
  Future<ProviderContainer> pumpWorkspace(WidgetTester tester) async {
    final now = DateTime(2026, 8);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          projectProvider('project-1').overrideWith(
            (ref) => ref.watch(loads) > 0
                ? const Stream.empty()
                : Stream.value(
                    Project(
                      id: 'project-1',
                      name: 'FlowMap example',
                      plantId: 'plant-1',
                      shiftPatternId: 'abc',
                      floatRedDays: 0,
                      floatGreenDays: 30,
                      occupationAmberPct: 80,
                      occupationRedPct: 100,
                      createdAt: now,
                      updatedAt: now,
                    ),
                  ),
          ),
          studiesProvider(
            'project-1',
          ).overrideWith((ref) => Stream.value(const [])),
          plantLinesProvider(
            'plant-1',
          ).overrideWith((ref) => Stream.value(const [])),
          projectRunsProvider(
            'project-1',
          ).overrideWith((ref) => Stream.value(const [])),
          simRunInputProvider(
            'project-1',
          ).overrideWith((ref) => ref.watch(assembled)),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ProjectWorkspaceScreen(projectId: 'project-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(ProjectWorkspaceScreen)),
    );
  }

  testWidgets('a run assembled again redraws the readiness strip alone', (
    tester,
  ) async {
    final container = await pumpWorkspace(tester);
    expect(find.textContaining('Cell 2D'), findsNothing);

    var redrawn = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is ProjectWorkspaceScreen) redrawn++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    container
        .read(assembled.notifier)
        .set(
          const SimRunInput(
            studies: [],
            workcenters: {},
            readiness: [
              StudyReadiness(
                studyId: 'study-1',
                name: 'Cell 2D',
                problems: [SimAssemblyProblem.unboundStep],
              ),
            ],
          ),
        );
    await tester.pumpAndSettle();

    expect(find.textContaining('Cell 2D'), findsOneWidget);
    expect(redrawn, 0);
  });

  testWidgets('the project read again leaves its menu standing', (
    tester,
  ) async {
    final container = await pumpWorkspace(tester);
    final menu = tester.element(find.byType(DocumentMenu));

    container.read(loads.notifier).another();
    await tester.pump();

    expect(container.read(projectProvider('project-1')).isLoading, isTrue);
    expect(menu.mounted, isTrue);
  });
}

class _Loads extends Notifier<int> {
  @override
  int build() => 0;

  void another() => state++;
}

class _Assembled extends Notifier<SimRunInput> {
  @override
  SimRunInput build() => const SimRunInput.empty();

  void set(SimRunInput input) => state = input;
}
