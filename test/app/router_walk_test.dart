import 'package:flowmap/src/features/about/presentation/about_screen.dart';
import 'package:flowmap/src/features/demand/presentation/demand_tab.dart';
import 'package:flowmap/src/features/documents/presentation/documents_screen.dart';
import 'package:flowmap/src/features/documents/presentation/templates_screen.dart';
import 'package:flowmap/src/features/flow/presentation/flow_tab.dart';
import 'package:flowmap/src/features/projects/presentation/project_settings_screen.dart';
import 'package:flowmap/src/features/resources/presentation/resources_screen.dart';
import 'package:flowmap/src/features/schedules/presentation/capacity_tab.dart';
import 'package:flowmap/src/features/settings/presentation/settings_screen.dart';
import 'package:flowmap/src/features/simulation/presentation/compare_view.dart';
import 'package:flowmap/src/features/simulation/presentation/float_matrix_table.dart';
import 'package:flowmap/src/features/simulation/presentation/gantt_view.dart';
import 'package:flowmap/src/features/simulation/presentation/occupation_view.dart';
import 'package:flowmap/src/features/simulation/presentation/production_plan_tab.dart';
import 'package:flowmap/src/features/simulation/presentation/run_overview.dart';
import 'package:flowmap/src/features/studies/presentation/study_settings_tab.dart';
import 'package:flowmap/src/features/summary/presentation/summary_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'shell_app.dart';

/// Every route in `router.dart` and the screen it opens (DESIGN.md §12.1).
///
/// **The app's own router, over the example project.** A link somebody kept, and
/// the location a window reopens on, are older than any shell around them: this
/// passed on the navigation rail before the sidebar replaced it (#116).
///
/// The screen is asked for by type and has to be on stage. All five views of a
/// study are built at once, and so are the pages under the one that shows.
void main() {
  late ShellApp app;

  setUpAll(() async {
    await loadRealFont();
    app = await ShellApp.open();
    await app.storeRun();
  });
  tearDownAll(() => app.close());

  testWidgets('every route opens the screen it always has', (tester) async {
    final project = '/projects/${app.projectId}';
    // Not the first, which is what a lost id would fall back to.
    final study = '$project/studies/${app.studies[1].id}';
    final ofStudy = '?study=${app.studies[1].id}';

    // By the route's own pattern: what is asked for, where that lands, and what
    // is on screen there.
    final expected = <String, List<(String, String, Type)>>{
      '/projects': [('/projects', '/projects', DocumentsScreen)],
      '/projects/:projectId': [(project, project, FlowTab)],
      '/projects/:projectId/studies/:studyId': [
        (study, '$study/flow', FlowTab),
      ],
      '/projects/:projectId/studies/:studyId/:tab': [
        ('$study/flow', '$study/flow', FlowTab),
        ('$study/settings', '$study/settings', StudySettingsTab),
        ('$study/capacity', '$study/capacity', CapacityTab),
        ('$study/demand', '$study/demand', DemandTab),
        ('$study/summary', '$study/summary', SummaryTab),
        ('$study/nothing', '$study/nothing', FlowTab),
      ],
      '/projects/:projectId/settings': [
        ('$project/settings', '$project/settings', ProjectSettingsScreen),
      ],
      '/projects/:projectId/exceptions': [
        ('$project/exceptions', '$project/settings', ProjectSettingsScreen),
      ],
      '/projects/:projectId/compare': [
        ('$project/compare', '$project/compare', CompareView),
      ],
      '/projects/:projectId/simulation': [
        ('$project/simulation', '$project/simulation/overview', RunOverview),
        (
          '$project/simulation$ofStudy',
          '$project/simulation/overview$ofStudy',
          RunOverview,
        ),
      ],
      '/projects/:projectId/simulation/:tab': [
        for (final (slug, view) in const [
          ('overview', RunOverview),
          ('plan', ProductionPlanTab),
          ('gantt', GanttView),
          ('occupation', OccupationView),
          ('float', FloatMatrixTable),
        ]) ...[
          ('$project/simulation/$slug', '$project/simulation/$slug', view),
          (
            '$project/simulation/$slug$ofStudy',
            '$project/simulation/$slug$ofStudy',
            view,
          ),
        ],
      ],
      '/templates': [('/templates', '/templates', TemplatesScreen)],
      '/resources': [('/resources', '/resources', ResourcesScreen)],
      '/settings': [('/settings', '/settings', SettingsScreen)],
      '/about': [('/about', '/about', AboutScreen)],
    };

    await app.pump(tester, location: '/projects');
    expect(
      patternsOf(app.router.configuration.routes).toSet(),
      expected.keys.toSet(),
      reason: 'a route was added or removed, and this list was not',
    );

    for (final (asked, resolved, screen) in expected.values.expand((c) => c)) {
      await app.go(tester, asked);
      expect(app.location, resolved, reason: asked);
      expect(find.byType(screen), findsOneWidget, reason: asked);
      if (screen == FlowTab && asked != project) {
        expect(
          tester.widget<FlowTab>(find.byType(FlowTab)).study.id,
          app.studies[1].id,
          reason: asked,
        );
      }
    }
  });
}

/// The full pattern of every route under [routes].
Iterable<String> patternsOf(
  List<RouteBase> routes, [
  String parent = '',
]) sync* {
  for (final route in routes) {
    final path = switch (route) {
      GoRoute(:final path) when parent.isEmpty => path,
      GoRoute(:final path) => '$parent/$path',
      _ => parent,
    };
    if (route is GoRoute) yield path;
    yield* patternsOf(route.routes, path);
  }
}
