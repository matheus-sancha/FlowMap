import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_pt.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('pt'),
  ];

  /// Application name, shown in the window title and the About screen.
  ///
  /// In en, this message translates to:
  /// **'FlowMap'**
  String get appTitle;

  /// No description provided for @navAllProjects.
  ///
  /// In en, this message translates to:
  /// **'All projects'**
  String get navAllProjects;

  /// No description provided for @navStudies.
  ///
  /// In en, this message translates to:
  /// **'Studies'**
  String get navStudies;

  /// No description provided for @navResults.
  ///
  /// In en, this message translates to:
  /// **'Results'**
  String get navResults;

  /// No description provided for @navResultsOnTime.
  ///
  /// In en, this message translates to:
  /// **'{percent} on time'**
  String navResultsOnTime(String percent);

  /// No description provided for @navCompare.
  ///
  /// In en, this message translates to:
  /// **'Compare'**
  String get navCompare;

  /// No description provided for @sidebarCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse the sidebar'**
  String get sidebarCollapse;

  /// No description provided for @sidebarExpand.
  ///
  /// In en, this message translates to:
  /// **'Expand the sidebar'**
  String get sidebarExpand;

  /// No description provided for @sidebarWidth.
  ///
  /// In en, this message translates to:
  /// **'Sidebar width'**
  String get sidebarWidth;

  /// No description provided for @navTemplates.
  ///
  /// In en, this message translates to:
  /// **'Study templates'**
  String get navTemplates;

  /// No description provided for @navResources.
  ///
  /// In en, this message translates to:
  /// **'Resources'**
  String get navResources;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @actionEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get actionEdit;

  /// No description provided for @actionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// No description provided for @actionArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get actionArchive;

  /// No description provided for @actionRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get actionRestore;

  /// No description provided for @actionSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @actionDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get actionDuplicate;

  /// No description provided for @actionRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get actionRename;

  /// No description provided for @fieldName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get fieldName;

  /// No description provided for @fieldNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get fieldNotes;

  /// No description provided for @fieldStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get fieldStart;

  /// No description provided for @fieldEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get fieldEnd;

  /// No description provided for @validationRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get validationRequired;

  /// No description provided for @validationNameTaken.
  ///
  /// In en, this message translates to:
  /// **'That name is already used here'**
  String get validationNameTaken;

  /// No description provided for @resourcesTitle.
  ///
  /// In en, this message translates to:
  /// **'Resources'**
  String get resourcesTitle;

  /// No description provided for @resourcesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No plant yet. Create one to start building studies.'**
  String get resourcesEmpty;

  /// No description provided for @resourcesShowArchived.
  ///
  /// In en, this message translates to:
  /// **'Show archived'**
  String get resourcesShowArchived;

  /// No description provided for @resourcesArchivedBadge.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get resourcesArchivedBadge;

  /// No description provided for @plant.
  ///
  /// In en, this message translates to:
  /// **'Plant'**
  String get plant;

  /// No description provided for @plantNew.
  ///
  /// In en, this message translates to:
  /// **'New Plant'**
  String get plantNew;

  /// No description provided for @productionCell.
  ///
  /// In en, this message translates to:
  /// **'Production cell'**
  String get productionCell;

  /// No description provided for @productionCells.
  ///
  /// In en, this message translates to:
  /// **'Production cells'**
  String get productionCells;

  /// No description provided for @productionCellNew.
  ///
  /// In en, this message translates to:
  /// **'New Production Cell'**
  String get productionCellNew;

  /// No description provided for @productionLine.
  ///
  /// In en, this message translates to:
  /// **'Production line'**
  String get productionLine;

  /// No description provided for @productionLines.
  ///
  /// In en, this message translates to:
  /// **'Production lines'**
  String get productionLines;

  /// No description provided for @productionLineNew.
  ///
  /// In en, this message translates to:
  /// **'New Production Line'**
  String get productionLineNew;

  /// No description provided for @workcenter.
  ///
  /// In en, this message translates to:
  /// **'Workcenter'**
  String get workcenter;

  /// No description provided for @studyTabCapacity.
  ///
  /// In en, this message translates to:
  /// **'Capacity'**
  String get studyTabCapacity;

  /// No description provided for @exceptionsScope.
  ///
  /// In en, this message translates to:
  /// **'Applies to the whole project — every study in it.'**
  String get exceptionsScope;

  /// No description provided for @projectSettings.
  ///
  /// In en, this message translates to:
  /// **'Project settings'**
  String get projectSettings;

  /// No description provided for @projectMenu.
  ///
  /// In en, this message translates to:
  /// **'Project menu'**
  String get projectMenu;

  /// No description provided for @projectCalendarExceptions.
  ///
  /// In en, this message translates to:
  /// **'Calendar exceptions'**
  String get projectCalendarExceptions;

  /// No description provided for @projectSettingsIdentity.
  ///
  /// In en, this message translates to:
  /// **'Identity'**
  String get projectSettingsIdentity;

  /// No description provided for @projectPatternHelp.
  ///
  /// In en, this message translates to:
  /// **'The shift pattern every workcenter in this project reads its open hours from. Changing it re-times every workcenter, and every figure derived from one.'**
  String get projectPatternHelp;

  /// No description provided for @calendarExceptions.
  ///
  /// In en, this message translates to:
  /// **'Exceptions'**
  String get calendarExceptions;

  /// No description provided for @schedulesTaktScope.
  ///
  /// In en, this message translates to:
  /// **'shared by every study on this line'**
  String get schedulesTaktScope;

  /// No description provided for @schedulesWorkcentersScope.
  ///
  /// In en, this message translates to:
  /// **'this study\'s flow'**
  String get schedulesWorkcentersScope;

  /// No description provided for @workcenters.
  ///
  /// In en, this message translates to:
  /// **'Workcenters'**
  String get workcenters;

  /// No description provided for @workcenterNew.
  ///
  /// In en, this message translates to:
  /// **'New Workcenter'**
  String get workcenterNew;

  /// No description provided for @workcenterType.
  ///
  /// In en, this message translates to:
  /// **'Workcenter type'**
  String get workcenterType;

  /// No description provided for @workcenterTypes.
  ///
  /// In en, this message translates to:
  /// **'Workcenter types'**
  String get workcenterTypes;

  /// No description provided for @workcenterTypeNew.
  ///
  /// In en, this message translates to:
  /// **'New workcenter type'**
  String get workcenterTypeNew;

  /// No description provided for @workcenterLines.
  ///
  /// In en, this message translates to:
  /// **'Drawn under these lines'**
  String get workcenterLines;

  /// No description provided for @workcenterLinesHelp.
  ///
  /// In en, this message translates to:
  /// **'Organisational only. Any study of any line can use this workcenter whichever boxes are ticked, and a workcenter that serves two lines belongs under both.'**
  String get workcenterLinesHelp;

  /// No description provided for @workcenterNoLines.
  ///
  /// In en, this message translates to:
  /// **'This plant has no production lines yet.'**
  String get workcenterNoLines;

  /// No description provided for @workcenterOnLines.
  ///
  /// In en, this message translates to:
  /// **'on {count} lines'**
  String workcenterOnLines(String count);

  /// No description provided for @workcenterRemoveFromLine.
  ///
  /// In en, this message translates to:
  /// **'Take out of {line}'**
  String workcenterRemoveFromLine(String line);

  /// No description provided for @workcenterDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the workcenter from the plant, not just from this line. Its schedules go with it.'**
  String get workcenterDeleteBody;

  /// No description provided for @workcenterTypeIcon.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get workcenterTypeIcon;

  /// No description provided for @workcenterTypeLabourPaced.
  ///
  /// In en, this message translates to:
  /// **'Operators set the pace'**
  String get workcenterTypeLabourPaced;

  /// No description provided for @workcenterCapacityType.
  ///
  /// In en, this message translates to:
  /// **'Workcenter Capacity Type'**
  String get workcenterCapacityType;

  /// No description provided for @workcenterCapacityMachine.
  ///
  /// In en, this message translates to:
  /// **'Machine Pace'**
  String get workcenterCapacityMachine;

  /// No description provided for @workcenterCapacityOperator.
  ///
  /// In en, this message translates to:
  /// **'Operator Pace'**
  String get workcenterCapacityOperator;

  /// No description provided for @workcenterTypeLabourPacedHelp.
  ///
  /// In en, this message translates to:
  /// **'Machine Pace: the machine runs at its own rate whoever is standing at it, and the crew only opens the shift — a second operator on one CNC does not double its output. Operator Pace: a bench, a booth or an inspection table, where the crew on shift is the throughput. Process times are entered as one operator\'s work either way. Setup and teardown are not: they take the time entered however many people are on shift, and hold the whole crew for it.'**
  String get workcenterTypeLabourPacedHelp;

  /// No description provided for @workcenterTypeNone.
  ///
  /// In en, this message translates to:
  /// **'No icon'**
  String get workcenterTypeNone;

  /// No description provided for @workcenterTypeEdit.
  ///
  /// In en, this message translates to:
  /// **'Workcenter type'**
  String get workcenterTypeEdit;

  /// No description provided for @iconMachining.
  ///
  /// In en, this message translates to:
  /// **'Machining'**
  String get iconMachining;

  /// No description provided for @iconLathe.
  ///
  /// In en, this message translates to:
  /// **'Lathe'**
  String get iconLathe;

  /// No description provided for @iconMilling.
  ///
  /// In en, this message translates to:
  /// **'Milling'**
  String get iconMilling;

  /// No description provided for @iconDrilling.
  ///
  /// In en, this message translates to:
  /// **'Drilling'**
  String get iconDrilling;

  /// No description provided for @iconGrinding.
  ///
  /// In en, this message translates to:
  /// **'Grinding'**
  String get iconGrinding;

  /// No description provided for @iconCutting.
  ///
  /// In en, this message translates to:
  /// **'Cutting'**
  String get iconCutting;

  /// No description provided for @iconBending.
  ///
  /// In en, this message translates to:
  /// **'Bending'**
  String get iconBending;

  /// No description provided for @iconPress.
  ///
  /// In en, this message translates to:
  /// **'Press'**
  String get iconPress;

  /// No description provided for @iconWelding.
  ///
  /// In en, this message translates to:
  /// **'Welding'**
  String get iconWelding;

  /// No description provided for @iconCladding.
  ///
  /// In en, this message translates to:
  /// **'Cladding'**
  String get iconCladding;

  /// No description provided for @iconHeatTreatment.
  ///
  /// In en, this message translates to:
  /// **'Heat treatment'**
  String get iconHeatTreatment;

  /// No description provided for @iconCoating.
  ///
  /// In en, this message translates to:
  /// **'Coating'**
  String get iconCoating;

  /// No description provided for @iconPainting.
  ///
  /// In en, this message translates to:
  /// **'Painting'**
  String get iconPainting;

  /// No description provided for @iconCleaning.
  ///
  /// In en, this message translates to:
  /// **'Cleaning'**
  String get iconCleaning;

  /// No description provided for @iconAssembly.
  ///
  /// In en, this message translates to:
  /// **'Assembly'**
  String get iconAssembly;

  /// No description provided for @iconRobot.
  ///
  /// In en, this message translates to:
  /// **'Robot'**
  String get iconRobot;

  /// No description provided for @iconConveyor.
  ///
  /// In en, this message translates to:
  /// **'Conveyor'**
  String get iconConveyor;

  /// No description provided for @iconInspection.
  ///
  /// In en, this message translates to:
  /// **'Inspection'**
  String get iconInspection;

  /// No description provided for @iconTesting.
  ///
  /// In en, this message translates to:
  /// **'Testing'**
  String get iconTesting;

  /// No description provided for @iconMeasuring.
  ///
  /// In en, this message translates to:
  /// **'Measuring'**
  String get iconMeasuring;

  /// No description provided for @iconPacking.
  ///
  /// In en, this message translates to:
  /// **'Packing'**
  String get iconPacking;

  /// No description provided for @iconStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get iconStorage;

  /// No description provided for @workcenterPool.
  ///
  /// In en, this message translates to:
  /// **'Workcenter pool'**
  String get workcenterPool;

  /// No description provided for @workcenterPools.
  ///
  /// In en, this message translates to:
  /// **'Workcenter pools'**
  String get workcenterPools;

  /// No description provided for @workcenterPoolNew.
  ///
  /// In en, this message translates to:
  /// **'New Pool'**
  String get workcenterPoolNew;

  /// No description provided for @workcenterPoolMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get workcenterPoolMembers;

  /// No description provided for @workcenterPoolEmpty.
  ///
  /// In en, this message translates to:
  /// **'A pool needs at least one workcenter.'**
  String get workcenterPoolEmpty;

  /// No description provided for @shiftPattern.
  ///
  /// In en, this message translates to:
  /// **'Shift pattern'**
  String get shiftPattern;

  /// No description provided for @shiftPatterns.
  ///
  /// In en, this message translates to:
  /// **'Shift patterns'**
  String get shiftPatterns;

  /// No description provided for @shiftPatternNew.
  ///
  /// In en, this message translates to:
  /// **'New shift pattern'**
  String get shiftPatternNew;

  /// No description provided for @shiftPatternCycle.
  ///
  /// In en, this message translates to:
  /// **'Cycle'**
  String get shiftPatternCycle;

  /// No description provided for @shiftPatternCycleFixedWeekly.
  ///
  /// In en, this message translates to:
  /// **'Fixed Weekly'**
  String get shiftPatternCycleFixedWeekly;

  /// No description provided for @shiftPatternCycleRotating.
  ///
  /// In en, this message translates to:
  /// **'Rotating (Continuous)'**
  String get shiftPatternCycleRotating;

  /// No description provided for @shiftPatternWorkingDays.
  ///
  /// In en, this message translates to:
  /// **'Base working days'**
  String get shiftPatternWorkingDays;

  /// No description provided for @shiftPatternShifts.
  ///
  /// In en, this message translates to:
  /// **'Shifts'**
  String get shiftPatternShifts;

  /// No description provided for @shiftPatternShiftNew.
  ///
  /// In en, this message translates to:
  /// **'Add Shift'**
  String get shiftPatternShiftNew;

  /// No description provided for @shiftPatternNoShifts.
  ///
  /// In en, this message translates to:
  /// **'A pattern needs at least one shift.'**
  String get shiftPatternNoShifts;

  /// No description provided for @shiftLabel.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get shiftLabel;

  /// No description provided for @shiftStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get shiftStart;

  /// No description provided for @shiftEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get shiftEnd;

  /// No description provided for @weekdayMon.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get weekdayMon;

  /// No description provided for @weekdayTue.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get weekdayTue;

  /// No description provided for @weekdayWed.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get weekdayWed;

  /// No description provided for @weekdayThu.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get weekdayThu;

  /// No description provided for @weekdayFri.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get weekdayFri;

  /// No description provided for @weekdaySat.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get weekdaySat;

  /// No description provided for @weekdaySun.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get weekdaySun;

  /// No description provided for @confirmDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String confirmDeleteTitle(String name);

  /// No description provided for @confirmDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone.'**
  String get confirmDeleteBody;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow the system'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsDateFormat.
  ///
  /// In en, this message translates to:
  /// **'Date format'**
  String get settingsDateFormat;

  /// No description provided for @comingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get comingSoon;

  /// No description provided for @valueNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get valueNone;

  /// No description provided for @workcenterAddExisting.
  ///
  /// In en, this message translates to:
  /// **'Add Existing'**
  String get workcenterAddExisting;

  /// No description provided for @workcenterNoneToAdd.
  ///
  /// In en, this message translates to:
  /// **'Every workcenter in this plant is already on this line.'**
  String get workcenterNoneToAdd;

  /// No description provided for @workcenterTypeUnset.
  ///
  /// In en, this message translates to:
  /// **'No type'**
  String get workcenterTypeUnset;

  /// No description provided for @workcenterTypeDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Workcenters using this type keep working; their type is cleared.'**
  String get workcenterTypeDeleteBody;

  /// No description provided for @workcenterPoolNoCandidates.
  ///
  /// In en, this message translates to:
  /// **'This plant has no workcenters yet.'**
  String get workcenterPoolNoCandidates;

  /// No description provided for @resourcesUnassigned.
  ///
  /// In en, this message translates to:
  /// **'Not on a line'**
  String get resourcesUnassigned;

  /// No description provided for @resourcesUnassignedHelp.
  ///
  /// In en, this message translates to:
  /// **'Workcenters that belong to the plant but are not drawn under a production line.'**
  String get resourcesUnassignedHelp;

  /// No description provided for @shiftPatternRotatingHelp.
  ///
  /// In en, this message translates to:
  /// **'Runs every day. Shifts are time windows, not crews — four crews rotating through two 12-hour windows is two shifts here, because capacity comes from the windows covered.'**
  String get shiftPatternRotatingHelp;

  /// No description provided for @shiftPatternEveryDay.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get shiftPatternEveryDay;

  /// No description provided for @shiftPatternNoWorkingDays.
  ///
  /// In en, this message translates to:
  /// **'No working days'**
  String get shiftPatternNoWorkingDays;

  /// No description provided for @shiftPatternOpenPerDay.
  ///
  /// In en, this message translates to:
  /// **'Open {duration}/day'**
  String shiftPatternOpenPerDay(String duration);

  /// No description provided for @shiftBreakMinutes.
  ///
  /// In en, this message translates to:
  /// **'Break (min)'**
  String get shiftBreakMinutes;

  /// No description provided for @shiftBreakOf.
  ///
  /// In en, this message translates to:
  /// **'Break {duration}'**
  String shiftBreakOf(String duration);

  /// No description provided for @projectNew.
  ///
  /// In en, this message translates to:
  /// **'New Project'**
  String get projectNew;

  /// No description provided for @projectsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No projects yet.'**
  String get projectsEmpty;

  /// No description provided for @projectMissing.
  ///
  /// In en, this message translates to:
  /// **'That project no longer exists.'**
  String get projectMissing;

  /// No description provided for @projectNeedsPlant.
  ///
  /// In en, this message translates to:
  /// **'Create a plant in Resources before starting a project.'**
  String get projectNeedsPlant;

  /// No description provided for @projectPlantHelp.
  ///
  /// In en, this message translates to:
  /// **'The plant this project\'s studies run on. Choosing another moves the whole project there: workcenters, pools, cells and lines are found by name, and anything missing is copied across. The plant it leaves is not changed.'**
  String get projectPlantHelp;

  /// No description provided for @projectDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Its studies, schedules and flows go with it. This cannot be undone.'**
  String get projectDeleteBody;

  /// No description provided for @study.
  ///
  /// In en, this message translates to:
  /// **'Study'**
  String get study;

  /// No description provided for @studyNew.
  ///
  /// In en, this message translates to:
  /// **'New Study'**
  String get studyNew;

  /// No description provided for @studiesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No studies in this project yet.'**
  String get studiesEmpty;

  /// No description provided for @studyNameHint.
  ///
  /// In en, this message translates to:
  /// **'Current state'**
  String get studyNameHint;

  /// No description provided for @studyNeedsLine.
  ///
  /// In en, this message translates to:
  /// **'This plant has no production lines yet.'**
  String get studyNeedsLine;

  /// No description provided for @studyLineHelp.
  ///
  /// In en, this message translates to:
  /// **'A study belongs to one line. Several studies of the same line are scenarios; only one can be selected for a simulation.'**
  String get studyLineHelp;

  /// No description provided for @studyDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Its flow and annotations go with it. This cannot be undone.'**
  String get studyDeleteBody;

  /// No description provided for @studyActions.
  ///
  /// In en, this message translates to:
  /// **'Actions for {name}'**
  String studyActions(String name);

  /// No description provided for @studyInRun.
  ///
  /// In en, this message translates to:
  /// **'Included in the simulation'**
  String get studyInRun;

  /// No description provided for @studyTabSettings.
  ///
  /// In en, this message translates to:
  /// **'Study settings'**
  String get studyTabSettings;

  /// No description provided for @studyTabTakt.
  ///
  /// In en, this message translates to:
  /// **'Flow Takt'**
  String get studyTabTakt;

  /// No description provided for @studySettingsIdentity.
  ///
  /// In en, this message translates to:
  /// **'Identity'**
  String get studySettingsIdentity;

  /// No description provided for @studySettingsInRuns.
  ///
  /// In en, this message translates to:
  /// **'Simulation settings'**
  String get studySettingsInRuns;

  /// No description provided for @studyName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get studyName;

  /// No description provided for @studyLine.
  ///
  /// In en, this message translates to:
  /// **'Production line'**
  String get studyLine;

  /// No description provided for @studyIncludeInRuns.
  ///
  /// In en, this message translates to:
  /// **'Include in simulation'**
  String get studyIncludeInRuns;

  /// No description provided for @studyIncludeInRunsHelp.
  ///
  /// In en, this message translates to:
  /// **'A run takes every included study at once, contending for the same plant.'**
  String get studyIncludeInRunsHelp;

  /// No description provided for @studyWipCap.
  ///
  /// In en, this message translates to:
  /// **'WIP cap'**
  String get studyWipCap;

  /// No description provided for @studyWipCapUnlimited.
  ///
  /// In en, this message translates to:
  /// **'Unlimited'**
  String get studyWipCapUnlimited;

  /// No description provided for @studyWipCapHelp.
  ///
  /// In en, this message translates to:
  /// **'The most orders this study may have in the flow at once. A release waits for a completion, which is what makes the flow pulled rather than pushed. Blank is unlimited.'**
  String get studyWipCapHelp;

  /// No description provided for @studyTabFlow.
  ///
  /// In en, this message translates to:
  /// **'Flow'**
  String get studyTabFlow;

  /// No description provided for @studyTabDemand.
  ///
  /// In en, this message translates to:
  /// **'Demand'**
  String get studyTabDemand;

  /// No description provided for @studyTabSummary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get studyTabSummary;

  /// No description provided for @actionMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get actionMoveUp;

  /// No description provided for @actionMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get actionMoveDown;

  /// No description provided for @validationNotADuration.
  ///
  /// In en, this message translates to:
  /// **'Not a time'**
  String get validationNotADuration;

  /// No description provided for @validationNotADate.
  ///
  /// In en, this message translates to:
  /// **'Not a date'**
  String get validationNotADate;

  /// No description provided for @validationPositiveNumber.
  ///
  /// In en, this message translates to:
  /// **'A number above zero'**
  String get validationPositiveNumber;

  /// No description provided for @validationUnknownUnit.
  ///
  /// In en, this message translates to:
  /// **'Not a unit — try days, hours, min or s'**
  String get validationUnknownUnit;

  /// No description provided for @validationNotAPercentage.
  ///
  /// In en, this message translates to:
  /// **'A percentage between 0 and 100'**
  String get validationNotAPercentage;

  /// No description provided for @validationPositiveWhole.
  ///
  /// In en, this message translates to:
  /// **'A whole number above zero'**
  String get validationPositiveWhole;

  /// No description provided for @validationUnknownPart.
  ///
  /// In en, this message translates to:
  /// **'No part with that number in this study'**
  String get validationUnknownPart;

  /// No description provided for @stepProblemNoProcessTime.
  ///
  /// In en, this message translates to:
  /// **'This part has no process time here.'**
  String get stepProblemNoProcessTime;

  /// No description provided for @stepEquivalence.
  ///
  /// In en, this message translates to:
  /// **'Equivalent'**
  String get stepEquivalence;

  /// No description provided for @footerEquivalence.
  ///
  /// In en, this message translates to:
  /// **'Equivalent'**
  String get footerEquivalence;

  /// No description provided for @footerEquivalenceHelp.
  ///
  /// In en, this message translates to:
  /// **'This part\'s process time across the flow divided by the flow equivalent\'s. 1.13 means it consumes 1.13 takts of the line\'s capacity. Work only: changeovers are not counted.'**
  String get footerEquivalenceHelp;

  /// No description provided for @flowSourceNeedsDemand.
  ///
  /// In en, this message translates to:
  /// **'Needs at least one part in the Demand tab'**
  String get flowSourceNeedsDemand;

  /// No description provided for @mm3.
  ///
  /// In en, this message translates to:
  /// **'MM3'**
  String get mm3;

  /// No description provided for @mm3Column.
  ///
  /// In en, this message translates to:
  /// **'MM3'**
  String get mm3Column;

  /// No description provided for @mm3Scope.
  ///
  /// In en, this message translates to:
  /// **'Measured over'**
  String get mm3Scope;

  /// No description provided for @mm3WholeFlow.
  ///
  /// In en, this message translates to:
  /// **'Whole flow'**
  String get mm3WholeFlow;

  /// No description provided for @mm3Smoothness.
  ///
  /// In en, this message translates to:
  /// **'Average deviation'**
  String get mm3Smoothness;

  /// No description provided for @mm3SmoothnessHelp.
  ///
  /// In en, this message translates to:
  /// **'How far the moving average sits from 1.0 on average. 1.0 is one takt of the scope\'s capacity per order, which is a perfectly levelled sequence.'**
  String get mm3SmoothnessHelp;

  /// No description provided for @mm3SlotLoad.
  ///
  /// In en, this message translates to:
  /// **'Slot load'**
  String get mm3SlotLoad;

  /// No description provided for @mm3NoSequence.
  ///
  /// In en, this message translates to:
  /// **'No orders in the sequence yet.'**
  String get mm3NoSequence;

  /// No description provided for @mm3NotMeasurable.
  ///
  /// In en, this message translates to:
  /// **'Nothing to measure yet: the parts in this sequence have no process times in this scope.'**
  String get mm3NotMeasurable;

  /// No description provided for @mm3Help.
  ///
  /// In en, this message translates to:
  /// **'A centred moving average of three over the sequence, blank at both ends.'**
  String get mm3Help;

  /// No description provided for @summaryOccupation.
  ///
  /// In en, this message translates to:
  /// **'Occupation by workcenter'**
  String get summaryOccupation;

  /// No description provided for @summaryDemandTakt.
  ///
  /// In en, this message translates to:
  /// **'Demand takt'**
  String get summaryDemandTakt;

  /// No description provided for @summaryRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get summaryRequired;

  /// No description provided for @summaryAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get summaryAvailable;

  /// No description provided for @summaryOperatorsAllocated.
  ///
  /// In en, this message translates to:
  /// **'Operators allocated'**
  String get summaryOperatorsAllocated;

  /// No description provided for @summaryOperatorsNeeded.
  ///
  /// In en, this message translates to:
  /// **'Operators needed'**
  String get summaryOperatorsNeeded;

  /// No description provided for @summaryNoSteps.
  ///
  /// In en, this message translates to:
  /// **'This flow has no bound process steps yet.'**
  String get summaryNoSteps;

  /// No description provided for @summaryNothingToRank.
  ///
  /// In en, this message translates to:
  /// **'Nothing to rank yet: no step has both a schedule and demand.'**
  String get summaryNothingToRank;

  /// No description provided for @summaryOverloaded.
  ///
  /// In en, this message translates to:
  /// **'Above 100 %: this workcenter cannot do it however the sequence is arranged.'**
  String get summaryOverloaded;

  /// No description provided for @summaryWithinCapacity.
  ///
  /// In en, this message translates to:
  /// **'Within capacity for this period.'**
  String get summaryWithinCapacity;

  /// No description provided for @summaryNoDemandTakt.
  ///
  /// In en, this message translates to:
  /// **'No demand takt yet: it needs a workcenter with hours and orders due in this period.'**
  String get summaryNoDemandTakt;

  /// No description provided for @summaryBottleneck.
  ///
  /// In en, this message translates to:
  /// **'Bottleneck: {name} at {occupation}'**
  String summaryBottleneck(String name, String occupation);

  /// No description provided for @summaryOrdersDue.
  ///
  /// In en, this message translates to:
  /// **'{count} orders due'**
  String summaryOrdersDue(String count);

  /// No description provided for @summaryVisitsHelp.
  ///
  /// In en, this message translates to:
  /// **'The flow routes through this workcenter {count} times, and every visit loads it.'**
  String summaryVisitsHelp(String count);

  /// No description provided for @summaryMissingTimes.
  ///
  /// In en, this message translates to:
  /// **'{count} parts due here have no process time, so the required hours are an understatement.'**
  String summaryMissingTimes(String count);

  /// No description provided for @summaryRequiredHelp.
  ///
  /// In en, this message translates to:
  /// **'{work} of process time plus {changeovers} changeovers worth {changeover}.'**
  String summaryRequiredHelp(
    String work,
    String changeovers,
    String changeover,
  );

  /// No description provided for @summaryOccupationHelp.
  ///
  /// In en, this message translates to:
  /// **'{occupation} = {required} required over {available} available.'**
  String summaryOccupationHelp(
    String occupation,
    String required,
    String available,
  );

  /// No description provided for @summaryOperatorHoursHelp.
  ///
  /// In en, this message translates to:
  /// **'Counted in operator-hours where operators set the pace: there, each open hour counts once per person on shift, and a changeover takes the whole crew.'**
  String get summaryOperatorHoursHelp;

  /// No description provided for @summaryPaceSetter.
  ///
  /// In en, this message translates to:
  /// **'Measured at {name}, the busiest workcenter, which has {available} available this period.'**
  String summaryPaceSetter(String name, String available);

  /// No description provided for @summaryPaceSetterClock.
  ///
  /// In en, this message translates to:
  /// **'That is time on the clock, not the operator-hours in its row below, because a takt is the time between two orders.'**
  String get summaryPaceSetterClock;

  /// No description provided for @summaryPaceSetterOneMachine.
  ///
  /// In en, this message translates to:
  /// **'This is one machine\'s time: its row below adds up several, and the configured takt is one machine\'s too.'**
  String get summaryPaceSetterOneMachine;

  /// No description provided for @summaryTaktConfigured.
  ///
  /// In en, this message translates to:
  /// **'Configured takt'**
  String get summaryTaktConfigured;

  /// No description provided for @summaryTaktConfiguredHelp.
  ///
  /// In en, this message translates to:
  /// **'The takt this line is set to run at, resolved at the pace-setting workcenter.'**
  String get summaryTaktConfiguredHelp;

  /// No description provided for @summaryTaktRaw.
  ///
  /// In en, this message translates to:
  /// **'Raw demand takt'**
  String get summaryTaktRaw;

  /// No description provided for @summaryTaktRawHelp.
  ///
  /// In en, this message translates to:
  /// **'Available time over {orders} orders due. What a visitor expects.'**
  String summaryTaktRawHelp(String orders);

  /// No description provided for @summaryTaktAdjusted.
  ///
  /// In en, this message translates to:
  /// **'Equivalent-adjusted demand takt'**
  String get summaryTaktAdjusted;

  /// No description provided for @summaryTaktAdjustedHelp.
  ///
  /// In en, this message translates to:
  /// **'Available time over {equivalents} part-equivalents due. What actually matters under a mixed part mix: an order worth two takts of work counts twice.'**
  String summaryTaktAdjustedHelp(String equivalents);

  /// No description provided for @actionImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get actionImport;

  /// No description provided for @importTitle.
  ///
  /// In en, this message translates to:
  /// **'Import from {file}'**
  String importTitle(String file);

  /// No description provided for @importSheet.
  ///
  /// In en, this message translates to:
  /// **'Sheet'**
  String get importSheet;

  /// No description provided for @importMapping.
  ///
  /// In en, this message translates to:
  /// **'Their columns to ours'**
  String get importMapping;

  /// No description provided for @importNotMapped.
  ///
  /// In en, this message translates to:
  /// **'Not mapped'**
  String get importNotMapped;

  /// No description provided for @importColumnNumber.
  ///
  /// In en, this message translates to:
  /// **'Column {n}'**
  String importColumnNumber(String n);

  /// No description provided for @importUnmapped.
  ///
  /// In en, this message translates to:
  /// **'Nothing found for: {columns}. Those values will be left as they are.'**
  String importUnmapped(String columns);

  /// No description provided for @importPreview.
  ///
  /// In en, this message translates to:
  /// **'What will go in'**
  String get importPreview;

  /// No description provided for @importCountOk.
  ///
  /// In en, this message translates to:
  /// **'{count} rows ready'**
  String importCountOk(String count);

  /// No description provided for @importCountSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count} skipped'**
  String importCountSkipped(String count);

  /// No description provided for @importCountWarned.
  ///
  /// In en, this message translates to:
  /// **'{count} to look at'**
  String importCountWarned(String count);

  /// No description provided for @importPreviewTruncated.
  ///
  /// In en, this message translates to:
  /// **'and {count} more rows'**
  String importPreviewTruncated(String count);

  /// No description provided for @importAccept.
  ///
  /// In en, this message translates to:
  /// **'Import {count} Rows'**
  String importAccept(String count);

  /// No description provided for @importDone.
  ///
  /// In en, this message translates to:
  /// **'Imported {count} rows.'**
  String importDone(String count);

  /// No description provided for @importFailed.
  ///
  /// In en, this message translates to:
  /// **'Nothing was imported: {error}'**
  String importFailed(String error);

  /// No description provided for @importUnreadable.
  ///
  /// In en, this message translates to:
  /// **'That file could not be read: {error}'**
  String importUnreadable(String error);

  /// No description provided for @importUnreadableType.
  ///
  /// In en, this message translates to:
  /// **'only .xlsx, .csv and .txt files can be imported.'**
  String get importUnreadableType;

  /// No description provided for @importUnreadableNotWorkbook.
  ///
  /// In en, this message translates to:
  /// **'it is not an .xlsx workbook. If it is an older .xls file or has a password, save it as an .xlsx without one first.'**
  String get importUnreadableNotWorkbook;

  /// No description provided for @importUnreadableDamaged.
  ///
  /// In en, this message translates to:
  /// **'the workbook is damaged or incomplete. Open it in your spreadsheet program and save it again.'**
  String get importUnreadableDamaged;

  /// No description provided for @importUnreadableTooLarge.
  ///
  /// In en, this message translates to:
  /// **'the workbook is too large. Save a copy with only the sheet to import.'**
  String get importUnreadableTooLarge;

  /// No description provided for @importEmpty.
  ///
  /// In en, this message translates to:
  /// **'That file has no rows under a heading row.'**
  String get importEmpty;

  /// No description provided for @importIssueMissingPart.
  ///
  /// In en, this message translates to:
  /// **'No part number'**
  String get importIssueMissingPart;

  /// No description provided for @importIssueDuplicatePart.
  ///
  /// In en, this message translates to:
  /// **'This part appears twice in the file'**
  String get importIssueDuplicatePart;

  /// No description provided for @importIssueNeedBeforeMaterial.
  ///
  /// In en, this message translates to:
  /// **'Needed before its material arrives'**
  String get importIssueNeedBeforeMaterial;

  /// No description provided for @fieldNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get fieldNote;

  /// No description provided for @exceptions.
  ///
  /// In en, this message translates to:
  /// **'Calendar exceptions'**
  String get exceptions;

  /// No description provided for @exceptionNew.
  ///
  /// In en, this message translates to:
  /// **'New Exception'**
  String get exceptionNew;

  /// No description provided for @exceptionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'None. The plant runs its shift pattern every working day.'**
  String get exceptionsEmpty;

  /// No description provided for @exceptionsHelp.
  ///
  /// In en, this message translates to:
  /// **'Holidays, shutdowns and extra hours. The most specific scope wins, so a plant-wide shutdown can be overridden by opening one workcenter that Saturday.'**
  String get exceptionsHelp;

  /// No description provided for @exceptionKindNonWorking.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get exceptionKindNonWorking;

  /// No description provided for @exceptionKindExtraWorking.
  ///
  /// In en, this message translates to:
  /// **'Extra Hours'**
  String get exceptionKindExtraWorking;

  /// No description provided for @exceptionScope.
  ///
  /// In en, this message translates to:
  /// **'Applies to'**
  String get exceptionScope;

  /// No description provided for @exceptionScopePlant.
  ///
  /// In en, this message translates to:
  /// **'Whole plant'**
  String get exceptionScopePlant;

  /// No description provided for @exceptionScopeHelp.
  ///
  /// In en, this message translates to:
  /// **'A pool can be chosen under Workcenter; it is saved as one exception per member.'**
  String get exceptionScopeHelp;

  /// No description provided for @exceptionOperatorsHelp.
  ///
  /// In en, this message translates to:
  /// **'Who is on each shift that day. A zero closes that shift.'**
  String get exceptionOperatorsHelp;

  /// No description provided for @exceptionDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this exception?'**
  String get exceptionDeleteTitle;

  /// No description provided for @flowEndpointRename.
  ///
  /// In en, this message translates to:
  /// **'Rename endpoint'**
  String get flowEndpointRename;

  /// No description provided for @demandProject.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get demandProject;

  /// No description provided for @demandDeleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete All Orders'**
  String get demandDeleteAll;

  /// No description provided for @demandDeleteAllBody.
  ///
  /// In en, this message translates to:
  /// **'Every order in the sequence goes. The parts and their process times stay.'**
  String get demandDeleteAllBody;

  /// No description provided for @stepCycleTime.
  ///
  /// In en, this message translates to:
  /// **'Takt C/T'**
  String get stepCycleTime;

  /// No description provided for @demandParts.
  ///
  /// In en, this message translates to:
  /// **'Parts'**
  String get demandParts;

  /// No description provided for @demandSequence.
  ///
  /// In en, this message translates to:
  /// **'Sequence'**
  String get demandSequence;

  /// No description provided for @demandPartNumber.
  ///
  /// In en, this message translates to:
  /// **'Part number'**
  String get demandPartNumber;

  /// No description provided for @demandDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get demandDescription;

  /// No description provided for @demandTotal.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get demandTotal;

  /// No description provided for @demandBatchSize.
  ///
  /// In en, this message translates to:
  /// **'Batch size'**
  String get demandBatchSize;

  /// No description provided for @demandBatchNumber.
  ///
  /// In en, this message translates to:
  /// **'Batch no.'**
  String get demandBatchNumber;

  /// No description provided for @demandBatchNumberHelp.
  ///
  /// In en, this message translates to:
  /// **'Your own identifier for this batch of this part — whatever the paperwork calls it. Free text: nothing matches on it, duplicates are allowed and it may be left blank. It appears on the production plan so a printed order can be found in your system.'**
  String get demandBatchNumberHelp;

  /// No description provided for @demandNeedDate.
  ///
  /// In en, this message translates to:
  /// **'Need date'**
  String get demandNeedDate;

  /// No description provided for @demandMaterialDate.
  ///
  /// In en, this message translates to:
  /// **'Material date'**
  String get demandMaterialDate;

  /// No description provided for @demandMaterialDateHelp.
  ///
  /// In en, this message translates to:
  /// **'optional'**
  String get demandMaterialDateHelp;

  /// No description provided for @demandUnbound.
  ///
  /// In en, this message translates to:
  /// **'not bound'**
  String get demandUnbound;

  /// No description provided for @demandTimesHelp.
  ///
  /// In en, this message translates to:
  /// **'Per piece. Type 30:00:00, 1.5h, 90min or 2d; a bare number is read as hours. Leave a cell blank where the part skips the step.'**
  String get demandTimesHelp;

  /// No description provided for @demandSequenceHelp.
  ///
  /// In en, this message translates to:
  /// **'The order the plant will build in. Nothing reorders it but you.'**
  String get demandSequenceHelp;

  /// No description provided for @demandNoSteps.
  ///
  /// In en, this message translates to:
  /// **'This flow has no process steps yet, so there is nothing to cost a part against.'**
  String get demandNoSteps;

  /// No description provided for @demandNeedsPart.
  ///
  /// In en, this message translates to:
  /// **'Add a part before adding orders.'**
  String get demandNeedsPart;

  /// No description provided for @demandPartDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Its process times go with it, and every order for it leaves the sequence.'**
  String get demandPartDeleteBody;

  /// No description provided for @takt.
  ///
  /// In en, this message translates to:
  /// **'Takt'**
  String get takt;

  /// No description provided for @taktUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get taktUnit;

  /// No description provided for @taktPeriodDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this takt period?'**
  String get taktPeriodDeleteTitle;

  /// No description provided for @unitDays.
  ///
  /// In en, this message translates to:
  /// **'days'**
  String get unitDays;

  /// No description provided for @unitHours.
  ///
  /// In en, this message translates to:
  /// **'hours'**
  String get unitHours;

  /// No description provided for @unitMinutes.
  ///
  /// In en, this message translates to:
  /// **'minutes'**
  String get unitMinutes;

  /// No description provided for @unitSeconds.
  ///
  /// In en, this message translates to:
  /// **'seconds'**
  String get unitSeconds;

  /// No description provided for @unitDaysShort.
  ///
  /// In en, this message translates to:
  /// **'d'**
  String get unitDaysShort;

  /// No description provided for @unitHoursShort.
  ///
  /// In en, this message translates to:
  /// **'h'**
  String get unitHoursShort;

  /// No description provided for @unitMinutesShort.
  ///
  /// In en, this message translates to:
  /// **'min'**
  String get unitMinutesShort;

  /// No description provided for @unitSecondsShort.
  ///
  /// In en, this message translates to:
  /// **'s'**
  String get unitSecondsShort;

  /// No description provided for @schedulePeriodDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this schedule period?'**
  String get schedulePeriodDeleteTitle;

  /// No description provided for @scheduleShifts.
  ///
  /// In en, this message translates to:
  /// **'Shifts'**
  String get scheduleShifts;

  /// No description provided for @scheduleOperatorsPerShift.
  ///
  /// In en, this message translates to:
  /// **'Operators per shift'**
  String get scheduleOperatorsPerShift;

  /// No description provided for @scheduleOperatorsHelp.
  ///
  /// In en, this message translates to:
  /// **'How many people are on each shift. A zero closes that shift. Whether more of them finish the work sooner is a property of the workcenter\'s type, not of this number — turn on “Operators set the pace” under Resources › Workcenter types, or the crew only opens the shift.'**
  String get scheduleOperatorsHelp;

  /// No description provided for @availability.
  ///
  /// In en, this message translates to:
  /// **'Availability'**
  String get availability;

  /// No description provided for @rework.
  ///
  /// In en, this message translates to:
  /// **'Rework'**
  String get rework;

  /// No description provided for @occupation.
  ///
  /// In en, this message translates to:
  /// **'Occupation'**
  String get occupation;

  /// No description provided for @workcentersTabEmpty.
  ///
  /// In en, this message translates to:
  /// **'Add steps to the flow to schedule their workcenters here.'**
  String get workcentersTabEmpty;

  /// No description provided for @workcentersTabPattern.
  ///
  /// In en, this message translates to:
  /// **'Shift pattern: {shifts}'**
  String workcentersTabPattern(String shifts);

  /// No description provided for @scheduleIssueEmpty.
  ///
  /// In en, this message translates to:
  /// **'No periods defined. Nothing here can be costed until there is at least one.'**
  String get scheduleIssueEmpty;

  /// No description provided for @scheduleIssueOverlap.
  ///
  /// In en, this message translates to:
  /// **'Two periods both cover {from} to {to}.'**
  String scheduleIssueOverlap(String from, String to);

  /// No description provided for @scheduleIssueGap.
  ///
  /// In en, this message translates to:
  /// **'No period covers {from} to {to}.'**
  String scheduleIssueGap(String from, String to);

  /// No description provided for @scheduleIssueInverted.
  ///
  /// In en, this message translates to:
  /// **'A period ends ({to}) before it starts ({from}).'**
  String scheduleIssueInverted(String from, String to);

  /// No description provided for @periodPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous period'**
  String get periodPrevious;

  /// No description provided for @periodNext.
  ///
  /// In en, this message translates to:
  /// **'Next period'**
  String get periodNext;

  /// No description provided for @periodMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get periodMonth;

  /// No description provided for @periodQuarterly.
  ///
  /// In en, this message translates to:
  /// **'Quarter'**
  String get periodQuarterly;

  /// No description provided for @periodSemesterly.
  ///
  /// In en, this message translates to:
  /// **'Semester'**
  String get periodSemesterly;

  /// No description provided for @periodYearly.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get periodYearly;

  /// No description provided for @periodQuarter.
  ///
  /// In en, this message translates to:
  /// **'Q{quarter} {year}'**
  String periodQuarter(String quarter, String year);

  /// No description provided for @periodSemester.
  ///
  /// In en, this message translates to:
  /// **'H{half} {year}'**
  String periodSemester(String half, String year);

  /// No description provided for @periodVariesHelp.
  ///
  /// In en, this message translates to:
  /// **'Takt or staffing changes inside this period. The map shows the state on its first day.'**
  String get periodVariesHelp;

  /// No description provided for @footerTaktHelp.
  ///
  /// In en, this message translates to:
  /// **'The rhythm of the production line in this period — one order leaves the line every takt.'**
  String get footerTaktHelp;

  /// No description provided for @footerProcessTimeHelp.
  ///
  /// In en, this message translates to:
  /// **'Every step\'s process time added up. Value-adding time only; waiting is not counted.'**
  String get footerProcessTimeHelp;

  /// No description provided for @footerLeadTimeHelp.
  ///
  /// In en, this message translates to:
  /// **'Process time plus every wait between steps — how long one order takes to cross the whole flow.'**
  String get footerLeadTimeHelp;

  /// No description provided for @footerPceHelp.
  ///
  /// In en, this message translates to:
  /// **'Process cycle efficiency: process time ÷ lead time. The share of elapsed time that is value-adding.'**
  String get footerPceHelp;

  /// No description provided for @flowSourceEquivalent.
  ///
  /// In en, this message translates to:
  /// **'Flow equivalent'**
  String get flowSourceEquivalent;

  /// No description provided for @flowSourceSinglePart.
  ///
  /// In en, this message translates to:
  /// **'One part (needs demand)'**
  String get flowSourceSinglePart;

  /// No description provided for @flowSourceWeighted.
  ///
  /// In en, this message translates to:
  /// **'All variants, weighted (needs demand)'**
  String get flowSourceWeighted;

  /// No description provided for @exportPdf.
  ///
  /// In en, this message translates to:
  /// **'Export PDF'**
  String get exportPdf;

  /// No description provided for @flowShowing.
  ///
  /// In en, this message translates to:
  /// **'Showing'**
  String get flowShowing;

  /// No description provided for @flowSupplier.
  ///
  /// In en, this message translates to:
  /// **'Supplier'**
  String get flowSupplier;

  /// No description provided for @flowCustomer.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get flowCustomer;

  /// No description provided for @flowFitToScreen.
  ///
  /// In en, this message translates to:
  /// **'Fit to Screen'**
  String get flowFitToScreen;

  /// No description provided for @flowZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get flowZoomIn;

  /// No description provided for @flowZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get flowZoomOut;

  /// No description provided for @flowAddStep.
  ///
  /// In en, this message translates to:
  /// **'Add step'**
  String get flowAddStep;

  /// The add control on one link of the map, named by the step or the customer the link runs into
  ///
  /// In en, this message translates to:
  /// **'Insert a step before {step}'**
  String flowInsertBefore(String step);

  /// Process time on a box with room for four rows. The value stream map abbreviation
  ///
  /// In en, this message translates to:
  /// **'C/T'**
  String get stepProcessTimeShort;

  /// No description provided for @stepChangeoverShort.
  ///
  /// In en, this message translates to:
  /// **'C/O'**
  String get stepChangeoverShort;

  /// No description provided for @availabilityShort.
  ///
  /// In en, this message translates to:
  /// **'Avail.'**
  String get availabilityShort;

  /// No description provided for @occupationShort.
  ///
  /// In en, this message translates to:
  /// **'Occ.'**
  String get occupationShort;

  /// The upper level of the lead-time ladder
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get flowLadderWaiting;

  /// The lower level of the lead-time ladder
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get flowLadderWorking;

  /// No description provided for @flowStepTarget.
  ///
  /// In en, this message translates to:
  /// **'Workcenter or pool'**
  String get flowStepTarget;

  /// No description provided for @flowStepTargetHelp.
  ///
  /// In en, this message translates to:
  /// **'A step runs on exactly one. A pool sends each order to whichever member frees first.'**
  String get flowStepTargetHelp;

  /// No description provided for @flowNodeNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get flowNodeNotes;

  /// No description provided for @flowMoveLeft.
  ///
  /// In en, this message translates to:
  /// **'Move earlier'**
  String get flowMoveLeft;

  /// No description provided for @flowMoveRight.
  ///
  /// In en, this message translates to:
  /// **'Move later'**
  String get flowMoveRight;

  /// No description provided for @flowDeleteNodeTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove this node from the flow?'**
  String get flowDeleteNodeTitle;

  /// No description provided for @stepProcessTime.
  ///
  /// In en, this message translates to:
  /// **'Process time'**
  String get stepProcessTime;

  /// No description provided for @stepSetup.
  ///
  /// In en, this message translates to:
  /// **'Setup'**
  String get stepSetup;

  /// No description provided for @stepTeardown.
  ///
  /// In en, this message translates to:
  /// **'Teardown'**
  String get stepTeardown;

  /// No description provided for @stepSetupHelp.
  ///
  /// In en, this message translates to:
  /// **'Rigging the workcenter for an order, in hours it can be used, as process times are. At 80% availability 1 hour takes 1 hour 15 minutes on the clock.'**
  String get stepSetupHelp;

  /// No description provided for @stepTeardownHelp.
  ///
  /// In en, this message translates to:
  /// **'Stripping the workcenter after an order. Charged together with the next order’s setup, because whether a strip-down is needed depends on what comes next.'**
  String get stepTeardownHelp;

  /// No description provided for @stepSamePart.
  ///
  /// In en, this message translates to:
  /// **'Same part'**
  String get stepSamePart;

  /// No description provided for @stepSamePartHelp.
  ///
  /// In en, this message translates to:
  /// **'How much of the setup and teardown is still charged when the previous order was the same part. 0% makes a repeat free; 100% means batching buys nothing.'**
  String get stepSamePartHelp;

  /// No description provided for @stepChangeover.
  ///
  /// In en, this message translates to:
  /// **'Changeover'**
  String get stepChangeover;

  /// No description provided for @laneCapacity.
  ///
  /// In en, this message translates to:
  /// **'Lane capacity (orders)'**
  String get laneCapacity;

  /// No description provided for @laneCapacityHelp.
  ///
  /// In en, this message translates to:
  /// **'How many orders fit here. Leave blank for unlimited. When it is full the workcenter behind cannot put its finished order down and stops, which is how congestion reaches back up the line. Separate from the pieces above: that figure is what is standing here today, this is what the floor allows.'**
  String get laneCapacityHelp;

  /// No description provided for @workcenterParallelCapacity.
  ///
  /// In en, this message translates to:
  /// **'Orders at once'**
  String get workcenterParallelCapacity;

  /// No description provided for @workcenterParallelCapacityHelp.
  ///
  /// In en, this message translates to:
  /// **'How many orders this workcenter runs side by side. One is a single machine. Above one it has that many independent units, each paying its own changeovers — and twice the capacity everywhere it is measured, unless operators set the pace: then the crew is the capacity. Use a pool instead when the machines are really separate and you want to see which ran what.'**
  String get workcenterParallelCapacityHelp;

  /// No description provided for @studyStartBuffer.
  ///
  /// In en, this message translates to:
  /// **'Start buffer (calendar days)'**
  String get studyStartBuffer;

  /// No description provided for @studyStartBufferHelp.
  ///
  /// In en, this message translates to:
  /// **'Extra margin ahead of the calculated start. A run begins at the first order\'s need date, less its theoretical lead time, less this. Calendar days, because slippage happens whether or not the plant is open.'**
  String get studyStartBufferHelp;

  /// No description provided for @studyPaceSetter.
  ///
  /// In en, this message translates to:
  /// **'Pacemaker'**
  String get studyPaceSetter;

  /// No description provided for @studyPaceSetterHelp.
  ///
  /// In en, this message translates to:
  /// **'The workcenter whose clock sets the release cadence, and whose lane decides when another order may start. Leave on automatic to use the busiest step.'**
  String get studyPaceSetterHelp;

  /// No description provided for @studyPaceSetterAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic — the busiest step'**
  String get studyPaceSetterAutomatic;

  /// No description provided for @studyPaceSetterLost.
  ///
  /// In en, this message translates to:
  /// **'{target} — no longer in this flow'**
  String studyPaceSetterLost(String target);

  /// No description provided for @studyPaceSetterDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted workcenter or pool'**
  String get studyPaceSetterDeleted;

  /// No description provided for @simBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get simBlocked;

  /// No description provided for @simBlockedHelp.
  ///
  /// In en, this message translates to:
  /// **'Time the workcenter spent holding a finished order because the lane ahead was full. Not counted as busy: a jammed workcenter is occupied and producing nothing.'**
  String get simBlockedHelp;

  /// No description provided for @simEmptySlotLaneFull.
  ///
  /// In en, this message translates to:
  /// **'Lane full'**
  String get simEmptySlotLaneFull;

  /// No description provided for @stepOperators.
  ///
  /// In en, this message translates to:
  /// **'Operators'**
  String get stepOperators;

  /// No description provided for @stepEquivalentTime.
  ///
  /// In en, this message translates to:
  /// **'Process specific takt time'**
  String get stepEquivalentTime;

  /// No description provided for @stepEquivalentFollowsTakt.
  ///
  /// In en, this message translates to:
  /// **'Follows takt'**
  String get stepEquivalentFollowsTakt;

  /// No description provided for @stepEquivalentHelp.
  ///
  /// In en, this message translates to:
  /// **'This step\'s own takt, used by the flow equivalent instead of the line\'s. Where workcenters of the same type next to each other share their work, this one also fills to it, on the map, in the Summary and in a run, unless it is the last of them, which takes the remainder. Leave blank to follow the line\'s takt. Set it where a full takt would skew the balance — an inspection worth a fraction of one. Days are this workcenter\'s productive days, so 1 day equals one takt-day.'**
  String get stepEquivalentHelp;

  /// No description provided for @stepProblemUnbound.
  ///
  /// In en, this message translates to:
  /// **'No workcenter or pool selected.'**
  String get stepProblemUnbound;

  /// No description provided for @stepProblemArchived.
  ///
  /// In en, this message translates to:
  /// **'Its workcenter has been archived or deleted.'**
  String get stepProblemArchived;

  /// No description provided for @stepProblemNoSchedule.
  ///
  /// In en, this message translates to:
  /// **'No schedule period covers this month.'**
  String get stepProblemNoSchedule;

  /// No description provided for @stepProblemEmptyPool.
  ///
  /// In en, this message translates to:
  /// **'This pool has no members.'**
  String get stepProblemEmptyPool;

  /// Tooltip on a process box whose step targets a pool rather than one workcenter.
  ///
  /// In en, this message translates to:
  /// **'Pool · {count} workcenters'**
  String stepPoolMembers(String count);

  /// No description provided for @inventoryModeQuantity.
  ///
  /// In en, this message translates to:
  /// **'Pieces'**
  String get inventoryModeQuantity;

  /// No description provided for @inventoryModeDuration.
  ///
  /// In en, this message translates to:
  /// **'Fixed Wait'**
  String get inventoryModeDuration;

  /// No description provided for @inventoryPieces.
  ///
  /// In en, this message translates to:
  /// **'Pieces waiting'**
  String get inventoryPieces;

  /// No description provided for @inventoryPiecesHelp.
  ///
  /// In en, this message translates to:
  /// **'Counted as days of stock: pieces ÷ the average batch size of this study\'s orders × takt of the period being viewed. One takt covers a whole order.'**
  String get inventoryPiecesHelp;

  /// No description provided for @inventoryWait.
  ///
  /// In en, this message translates to:
  /// **'Wait'**
  String get inventoryWait;

  /// No description provided for @inventoryWaitHelp.
  ///
  /// In en, this message translates to:
  /// **'A day is 24 hours here. Whether those hours pass on the clock or only while the plant runs is the switch below.'**
  String get inventoryWaitHelp;

  /// No description provided for @footerProcessTime.
  ///
  /// In en, this message translates to:
  /// **'Process time'**
  String get footerProcessTime;

  /// No description provided for @footerLeadTime.
  ///
  /// In en, this message translates to:
  /// **'Lead time (working days)'**
  String get footerLeadTime;

  /// No description provided for @footerLeadTimeRunning.
  ///
  /// In en, this message translates to:
  /// **'Lead time (running days)'**
  String get footerLeadTimeRunning;

  /// No description provided for @footerLeadTimeRunningHelp.
  ///
  /// In en, this message translates to:
  /// **'The working-day lead time × 7 ÷ the days the shift pattern works in a week: 1.4 for Monday to Friday, 1 when it runs every day. A planning figure rather than a measurement: a simulation walks each workcenter’s real calendar instead, so the two can differ and the run is what happened.'**
  String get footerLeadTimeRunningHelp;

  /// No description provided for @footerPce.
  ///
  /// In en, this message translates to:
  /// **'Process efficiency'**
  String get footerPce;

  /// No description provided for @exportGenerated.
  ///
  /// In en, this message translates to:
  /// **'FlowMap {build} · generated {timestamp}'**
  String exportGenerated(String build, String timestamp);

  /// No description provided for @exportSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to {path}'**
  String exportSaved(String path);

  /// No description provided for @simFilterStudies.
  ///
  /// In en, this message translates to:
  /// **'Studies'**
  String get simFilterStudies;

  /// No description provided for @simFilterCells.
  ///
  /// In en, this message translates to:
  /// **'Cells'**
  String get simFilterCells;

  /// No description provided for @simFilterLines.
  ///
  /// In en, this message translates to:
  /// **'Lines'**
  String get simFilterLines;

  /// No description provided for @simFilterPeriod.
  ///
  /// In en, this message translates to:
  /// **'Period'**
  String get simFilterPeriod;

  /// No description provided for @simFilterPeriodHelp.
  ///
  /// In en, this message translates to:
  /// **'Selects orders by their need date — the only one of an order’s dates that is never blank, so an order the run never completed still appears in its period. Workcenter utilisation and blocked time keep describing the whole run, because the run does not store what a windowed figure would need.'**
  String get simFilterPeriodHelp;

  /// No description provided for @simFilterPeriodStart.
  ///
  /// In en, this message translates to:
  /// **'First month'**
  String get simFilterPeriodStart;

  /// No description provided for @simFilterPeriodEnd.
  ///
  /// In en, this message translates to:
  /// **'Last month'**
  String get simFilterPeriodEnd;

  /// No description provided for @simFilterAll.
  ///
  /// In en, this message translates to:
  /// **'all'**
  String get simFilterAll;

  /// No description provided for @simFilterProjects.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get simFilterProjects;

  /// No description provided for @simFilterParts.
  ///
  /// In en, this message translates to:
  /// **'Part numbers'**
  String get simFilterParts;

  /// No description provided for @simFilterOrders.
  ///
  /// In en, this message translates to:
  /// **'Orders'**
  String get simFilterOrders;

  /// No description provided for @simFilterOrdersHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 5, 12'**
  String get simFilterOrdersHint;

  /// No description provided for @simFilterNoProject.
  ///
  /// In en, this message translates to:
  /// **'(no project)'**
  String get simFilterNoProject;

  /// No description provided for @simFilterOrdersEachStudy.
  ///
  /// In en, this message translates to:
  /// **'Order numbers repeat in every study — {count} studies are in view'**
  String simFilterOrdersEachStudy(int count);

  /// No description provided for @simFilterClear.
  ///
  /// In en, this message translates to:
  /// **'Clear Filters'**
  String get simFilterClear;

  /// No description provided for @simWorkcentersWholeRun.
  ///
  /// In en, this message translates to:
  /// **'Utilization and Blocked describe the whole run — the run does not store what a narrowed open time would need. The other columns follow the filter.'**
  String get simWorkcentersWholeRun;

  /// No description provided for @simulationRun.
  ///
  /// In en, this message translates to:
  /// **'Simulate'**
  String get simulationRun;

  /// No description provided for @simulationRunning.
  ///
  /// In en, this message translates to:
  /// **'Running…'**
  String get simulationRunning;

  /// No description provided for @dispatchFifo.
  ///
  /// In en, this message translates to:
  /// **'FIFO — by arrival'**
  String get dispatchFifo;

  /// No description provided for @dispatchLifo.
  ///
  /// In en, this message translates to:
  /// **'LIFO'**
  String get dispatchLifo;

  /// No description provided for @dispatchEarliestDueDate.
  ///
  /// In en, this message translates to:
  /// **'Earliest need date'**
  String get dispatchEarliestDueDate;

  /// No description provided for @dispatchShortestProcessing.
  ///
  /// In en, this message translates to:
  /// **'Shortest processing time'**
  String get dispatchShortestProcessing;

  /// No description provided for @simulationNoStudies.
  ///
  /// In en, this message translates to:
  /// **'No study is selected for a run'**
  String get simulationNoStudies;

  /// No description provided for @simulationNoStudiesHelp.
  ///
  /// In en, this message translates to:
  /// **'Flag a study in the sidebar. Several studies of one line are scenarios of one reality, so a run takes at most one of each.'**
  String get simulationNoStudiesHelp;

  /// No description provided for @simProblemNoTakt.
  ///
  /// In en, this message translates to:
  /// **'No takt period covers the day this study would start.'**
  String get simProblemNoTakt;

  /// No description provided for @simProblemNoOrders.
  ///
  /// In en, this message translates to:
  /// **'The demand sequence is empty — there is nothing to release.'**
  String get simProblemNoOrders;

  /// No description provided for @simProblemUnboundStep.
  ///
  /// In en, this message translates to:
  /// **'A step targets no workcenter, or its pool is empty.'**
  String get simProblemUnboundStep;

  /// No description provided for @simProblemNoPaceSetter.
  ///
  /// In en, this message translates to:
  /// **'No step can pace the releases: every one of them is unbound.'**
  String get simProblemNoPaceSetter;

  /// No description provided for @simWarningPaceSetterLost.
  ///
  /// In en, this message translates to:
  /// **'The chosen pacemaker is no longer in this flow, so the study is paced automatically.'**
  String get simWarningPaceSetterLost;

  /// No description provided for @simulationNeverRun.
  ///
  /// In en, this message translates to:
  /// **'No run yet'**
  String get simulationNeverRun;

  /// No description provided for @simulationNeverRunHelp.
  ///
  /// In en, this message translates to:
  /// **'Simulate runs every selected study against one model of the plant, so one line’s orders genuinely delay another’s.'**
  String get simulationNeverRunHelp;

  /// No description provided for @simulationAbortHorizon.
  ///
  /// In en, this message translates to:
  /// **'Demand exceeds capacity. {count} orders never completed, and the run was abandoned rather than looping forever.'**
  String simulationAbortHorizon(String count);

  /// No description provided for @simulationAbortNothingToRun.
  ///
  /// In en, this message translates to:
  /// **'Nothing could be started: every workcenter’s calendar is shut, or no study had a costable first order.'**
  String get simulationAbortNothingToRun;

  /// No description provided for @simulationUndelivered.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 order was never delivered} other{{count} orders were never delivered}}, and the run had nothing left to do. Check whether the takt schedule ended before every order opened, whether a workcenter still needed never opens again, and whether full lanes left workcenters blocking each other.'**
  String simulationUndelivered(int count);

  /// No description provided for @simOnTimeDelivery.
  ///
  /// In en, this message translates to:
  /// **'On-time delivery'**
  String get simOnTimeDelivery;

  /// No description provided for @simOnTimeOfOrders.
  ///
  /// In en, this message translates to:
  /// **'{onTime} of {orders} orders on time'**
  String simOnTimeOfOrders(String onTime, String orders);

  /// No description provided for @simOnTimeHelp.
  ///
  /// In en, this message translates to:
  /// **'An order is on time when it ends on or before its need date, at any hour of it. Counted over every order, not only the delivered ones: an order that never came out is not on time, whatever its need date says.'**
  String get simOnTimeHelp;

  /// No description provided for @simDelivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get simDelivered;

  /// No description provided for @simDeliveredOf.
  ///
  /// In en, this message translates to:
  /// **'{delivered} of {orders}'**
  String simDeliveredOf(String delivered, String orders);

  /// No description provided for @simAverageFloat.
  ///
  /// In en, this message translates to:
  /// **'Average float'**
  String get simAverageFloat;

  /// No description provided for @simAverageFloatHelp.
  ///
  /// In en, this message translates to:
  /// **'From order end to the end of the need date, averaged over the orders that finished. Positive is early, with that much time in hand; negative is late by that much. An order that never ended has no float and is left out here — it still counts as late above.'**
  String get simAverageFloatHelp;

  /// No description provided for @simAverageLeadTime.
  ///
  /// In en, this message translates to:
  /// **'Average lead time'**
  String get simAverageLeadTime;

  /// No description provided for @simAverageLeadTimeHelp.
  ///
  /// In en, this message translates to:
  /// **'Wall-clock time in the flow, from release to the last step.'**
  String get simAverageLeadTimeHelp;

  /// No description provided for @simTheoreticalLeadTime.
  ///
  /// In en, this message translates to:
  /// **'Theoretical lead time'**
  String get simTheoreticalLeadTime;

  /// No description provided for @simTheoreticalLeadTimeHelp.
  ///
  /// In en, this message translates to:
  /// **'What these orders would take flowing through the plant as it stands — the work, a full changeover at every step they visit and the stock standing in each queue — walked from each order\'s own release through the real calendars.'**
  String get simTheoreticalLeadTimeHelp;

  /// No description provided for @simLeadTimeEfficiency.
  ///
  /// In en, this message translates to:
  /// **'Lead-time efficiency'**
  String get simLeadTimeEfficiency;

  /// No description provided for @simLeadTimeEfficiencyHelp.
  ///
  /// In en, this message translates to:
  /// **'Theoretical ÷ actual. Above 100% the flow queued less than the standard expects; below 100% it queued more. Warm-up orders — those released before their line\'s first delivery, when the flow was still empty — are left out.'**
  String get simLeadTimeEfficiencyHelp;

  /// No description provided for @simEmptySlots.
  ///
  /// In en, this message translates to:
  /// **'Empty release slots'**
  String get simEmptySlots;

  /// No description provided for @compareStudiesDifference.
  ///
  /// In en, this message translates to:
  /// **'Studies Difference'**
  String get compareStudiesDifference;

  /// No description provided for @compareOccupation.
  ///
  /// In en, this message translates to:
  /// **'Occupation'**
  String get compareOccupation;

  /// No description provided for @compareLine.
  ///
  /// In en, this message translates to:
  /// **'Cell and line'**
  String get compareLine;

  /// No description provided for @compareSameStudy.
  ///
  /// In en, this message translates to:
  /// **'Pick two different studies.'**
  String get compareSameStudy;

  /// No description provided for @compareNeedsTwo.
  ///
  /// In en, this message translates to:
  /// **'Compare needs two studies of one cell and line'**
  String get compareNeedsTwo;

  /// No description provided for @compareNeedsTwoHelp.
  ///
  /// In en, this message translates to:
  /// **'Duplicate a study, change the copy, include the copy in the simulation instead of the original, and simulate. Each study is compared at its latest run.'**
  String get compareNeedsTwoHelp;

  /// No description provided for @compareDifferentBuilds.
  ///
  /// In en, this message translates to:
  /// **'These runs were made by different builds of FlowMap ({before} and {after}). A change in the app can move the numbers as much as a change in the plant.'**
  String compareDifferentBuilds(String before, String after);

  /// No description provided for @compareUnstamped.
  ///
  /// In en, this message translates to:
  /// **'not recorded'**
  String get compareUnstamped;

  /// No description provided for @compareNoInputs.
  ///
  /// In en, this message translates to:
  /// **'No input recorded on the two runs differs. Edits to a flow, its demand or its capacity are not stored as run inputs — if the two studies differ in one of those, that is the difference.'**
  String get compareNoInputs;

  /// No description provided for @compareResults.
  ///
  /// In en, this message translates to:
  /// **'Results'**
  String get compareResults;

  /// No description provided for @compareChange.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get compareChange;

  /// No description provided for @compareInput.
  ///
  /// In en, this message translates to:
  /// **'Input'**
  String get compareInput;

  /// No description provided for @compareDispatch.
  ///
  /// In en, this message translates to:
  /// **'Dispatch'**
  String get compareDispatch;

  /// No description provided for @comparePoints.
  ///
  /// In en, this message translates to:
  /// **'{delta} pts'**
  String comparePoints(String delta);

  /// No description provided for @simReport.
  ///
  /// In en, this message translates to:
  /// **'Simulation report'**
  String get simReport;

  /// No description provided for @simReportExport.
  ///
  /// In en, this message translates to:
  /// **'PDF report'**
  String get simReportExport;

  /// No description provided for @simReportInputs.
  ///
  /// In en, this message translates to:
  /// **'Inputs'**
  String get simReportInputs;

  /// No description provided for @simReportLateOrders.
  ///
  /// In en, this message translates to:
  /// **'Late orders'**
  String get simReportLateOrders;

  /// No description provided for @simReportNoneLate.
  ///
  /// In en, this message translates to:
  /// **'Every order in this view was on time.'**
  String get simReportNoneLate;

  /// No description provided for @simReportNotDelivered.
  ///
  /// In en, this message translates to:
  /// **'Not delivered'**
  String get simReportNotDelivered;

  /// No description provided for @simEmptySlotsHelp.
  ///
  /// In en, this message translates to:
  /// **'Slots that came round with nothing to put in them: the head of the sequence had no material yet, or the flow was already at its WIP cap. The sequence is the thing under study, so an empty slot is counted rather than quietly repaired.'**
  String get simEmptySlotsHelp;

  /// No description provided for @simByQueue.
  ///
  /// In en, this message translates to:
  /// **'Ranked by queue time'**
  String get simByQueue;

  /// No description provided for @simByShare.
  ///
  /// In en, this message translates to:
  /// **'Ranked by share of the flow'**
  String get simByShare;

  /// No description provided for @simRankingsHelp.
  ///
  /// In en, this message translates to:
  /// **'Both rankings are here because their disagreement is the diagnostic: a long queue at a workcenter that is not busy is a sequencing problem, not a capacity one.'**
  String get simRankingsHelp;

  /// No description provided for @simQueue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get simQueue;

  /// No description provided for @simQueueAverage.
  ///
  /// In en, this message translates to:
  /// **'Average queue'**
  String get simQueueAverage;

  /// No description provided for @simVisits.
  ///
  /// In en, this message translates to:
  /// **'Visits'**
  String get simVisits;

  /// No description provided for @simChangeovers.
  ///
  /// In en, this message translates to:
  /// **'Changeovers'**
  String get simChangeovers;

  /// No description provided for @utilization.
  ///
  /// In en, this message translates to:
  /// **'Utilization'**
  String get utilization;

  /// No description provided for @simUtilizationHelp.
  ///
  /// In en, this message translates to:
  /// **'Busy ÷ open time observed in this run. Not the same as occupation, which is required ÷ available before any run — where the two disagree, sequencing or starvation got in the way.'**
  String get simUtilizationHelp;

  /// No description provided for @simContributed.
  ///
  /// In en, this message translates to:
  /// **'Queue + processing + blocked'**
  String get simContributed;

  /// No description provided for @simShareOfFlow.
  ///
  /// In en, this message translates to:
  /// **'Share of flow'**
  String get simShareOfFlow;

  /// No description provided for @simPerPart.
  ///
  /// In en, this message translates to:
  /// **'Per part number'**
  String get simPerPart;

  /// No description provided for @simOrders.
  ///
  /// In en, this message translates to:
  /// **'Orders'**
  String get simOrders;

  /// No description provided for @simOnTime.
  ///
  /// In en, this message translates to:
  /// **'On time'**
  String get simOnTime;

  /// No description provided for @simNothingRanked.
  ///
  /// In en, this message translates to:
  /// **'No workcenter ran anything.'**
  String get simNothingRanked;

  /// No description provided for @simRunSpan.
  ///
  /// In en, this message translates to:
  /// **'{start} → {end}'**
  String simRunSpan(String start, String end);

  /// No description provided for @simEarlierRuns.
  ///
  /// In en, this message translates to:
  /// **'Earlier runs'**
  String get simEarlierRuns;

  /// No description provided for @simRunLabel.
  ///
  /// In en, this message translates to:
  /// **'{timestamp} · {rule}'**
  String simRunLabel(String timestamp, String rule);

  /// No description provided for @simulationRunFailed.
  ///
  /// In en, this message translates to:
  /// **'The run could not be completed'**
  String get simulationRunFailed;

  /// No description provided for @simProductionPlanHelp.
  ///
  /// In en, this message translates to:
  /// **'Rows are in sequence order, which is also release order: the engine releases strictly from the head of the sequence and never reorders it. Blank columns mean a run made before FlowMap recorded them.'**
  String get simProductionPlanHelp;

  /// No description provided for @simPlanOrder.
  ///
  /// In en, this message translates to:
  /// **'Order'**
  String get simPlanOrder;

  /// No description provided for @simPlanOrderStart.
  ///
  /// In en, this message translates to:
  /// **'Order start'**
  String get simPlanOrderStart;

  /// No description provided for @simPlanOrderEnd.
  ///
  /// In en, this message translates to:
  /// **'Order end'**
  String get simPlanOrderEnd;

  /// No description provided for @simPlanTakt.
  ///
  /// In en, this message translates to:
  /// **'Takt'**
  String get simPlanTakt;

  /// No description provided for @simPlanTheoreticalLeadTime.
  ///
  /// In en, this message translates to:
  /// **'Theoretical LT'**
  String get simPlanTheoreticalLeadTime;

  /// No description provided for @simPlanActualLeadTime.
  ///
  /// In en, this message translates to:
  /// **'Actual LT'**
  String get simPlanActualLeadTime;

  /// No description provided for @simPlanLeadTimeEfficiency.
  ///
  /// In en, this message translates to:
  /// **'Efficiency'**
  String get simPlanLeadTimeEfficiency;

  /// No description provided for @simRunQueuesMixed.
  ///
  /// In en, this message translates to:
  /// **'mixed'**
  String get simRunQueuesMixed;

  /// No description provided for @simRunRulesMixed.
  ///
  /// In en, this message translates to:
  /// **'Dispatch rules are mixed.'**
  String get simRunRulesMixed;

  /// No description provided for @simRunQueueRow.
  ///
  /// In en, this message translates to:
  /// **'{name}: {rule}'**
  String simRunQueueRow(String name, String rule);

  /// No description provided for @simRunDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'The run and everything it recorded go. The studies it was made from are untouched.'**
  String get simRunDeleteBody;

  /// No description provided for @simGanttView.
  ///
  /// In en, this message translates to:
  /// **'Gantt'**
  String get simGanttView;

  /// No description provided for @simGanttEmpty.
  ///
  /// In en, this message translates to:
  /// **'This run recorded no steps, so there is nothing to draw.'**
  String get simGanttEmpty;

  /// No description provided for @simGanttGapHelp.
  ///
  /// In en, this message translates to:
  /// **'A bar is the workcenter committed to that order, closed hours included. A gap is a workcenter not running: closed, or starved. How much of it was open at all is in the Queue table.'**
  String get simGanttGapHelp;

  /// No description provided for @simGanttOrder.
  ///
  /// In en, this message translates to:
  /// **'Order {number}'**
  String simGanttOrder(String number);

  /// No description provided for @simGanttProject.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get simGanttProject;

  /// No description provided for @simGanttCommitted.
  ///
  /// In en, this message translates to:
  /// **'Committed'**
  String get simGanttCommitted;

  /// No description provided for @simGanttTakt.
  ///
  /// In en, this message translates to:
  /// **'Takt'**
  String get simGanttTakt;

  /// No description provided for @simGanttProcess.
  ///
  /// In en, this message translates to:
  /// **'Process time'**
  String get simGanttProcess;

  /// No description provided for @simGanttWaited.
  ///
  /// In en, this message translates to:
  /// **'Waited before starting'**
  String get simGanttWaited;

  /// No description provided for @simGanttChangeover.
  ///
  /// In en, this message translates to:
  /// **'A changeover was paid to start it'**
  String get simGanttChangeover;

  /// No description provided for @simScheduleTail.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 order finished after {date} using the last defined schedule} other{{count} orders finished after {date} using the last defined schedule}}'**
  String simScheduleTail(int count, String date);

  /// No description provided for @simScheduleTailHelp.
  ///
  /// In en, this message translates to:
  /// **'A takt or workcenter schedule stops at that date. A workcenter past the end of its own schedule carries on with its last period; a line past its last takt period opens no more orders. That is not an error — a run goes until the last order completes — but the figures after that date may describe capacity nobody has defined. Extend the periods and run again to be sure of them.'**
  String get simScheduleTailHelp;

  /// No description provided for @settingsDisplay.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get settingsDisplay;

  /// No description provided for @settingsDateFormatHelp.
  ///
  /// In en, this message translates to:
  /// **'How dates are written and read across the app, including the Excel export. Independent of the interface language. ISO dates are always accepted when typing, whichever format is chosen.'**
  String get settingsDateFormatHelp;

  /// No description provided for @dateFormatLocale.
  ///
  /// In en, this message translates to:
  /// **'Follow the system language'**
  String get dateFormatLocale;

  /// No description provided for @dateFormatDayMonthYear.
  ///
  /// In en, this message translates to:
  /// **'Day/month/year'**
  String get dateFormatDayMonthYear;

  /// No description provided for @dateFormatMonthDayYear.
  ///
  /// In en, this message translates to:
  /// **'Month/day/year'**
  String get dateFormatMonthDayYear;

  /// No description provided for @dateFormatIso.
  ///
  /// In en, this message translates to:
  /// **'Year-month-day (ISO)'**
  String get dateFormatIso;

  /// No description provided for @simGanttLaneHolds.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Lane holds 1 order} other{Lane holds {count} orders}}'**
  String simGanttLaneHolds(int count);

  /// No description provided for @simGanttLaneUncapped.
  ///
  /// In en, this message translates to:
  /// **'Lane has no limit'**
  String get simGanttLaneUncapped;

  /// No description provided for @simGanttStillWaiting.
  ///
  /// In en, this message translates to:
  /// **'Still standing here when the run ended'**
  String get simGanttStillWaiting;

  /// No description provided for @simGanttRowsWorkcenters.
  ///
  /// In en, this message translates to:
  /// **'Workcenters'**
  String get simGanttRowsWorkcenters;

  /// No description provided for @simGanttRowsWithLanes.
  ///
  /// In en, this message translates to:
  /// **'Workcenters + lanes'**
  String get simGanttRowsWithLanes;

  /// No description provided for @simGanttRowsHelp.
  ///
  /// In en, this message translates to:
  /// **'Whether the queue bands between workcenters are drawn. Without them the chart reads as a flow; with them it reads as a queue.'**
  String get simGanttRowsHelp;

  /// No description provided for @simGanttZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get simGanttZoomIn;

  /// No description provided for @simGanttZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get simGanttZoomOut;

  /// No description provided for @simGanttFloored.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 bar drawn wider than it is} other{{count} bars drawn wider than they are}}'**
  String simGanttFloored(int count);

  /// No description provided for @simGanttFlooredHelp.
  ///
  /// In en, this message translates to:
  /// **'At this zoom these steps are thinner than a pixel, so they are drawn at the minimum width to keep them visible. Their position is exact; their width is not. Zoom in and the note goes.'**
  String get simGanttFlooredHelp;

  /// No description provided for @exportExcel.
  ///
  /// In en, this message translates to:
  /// **'Export to Excel'**
  String get exportExcel;

  /// No description provided for @simExportRunSheet.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get simExportRunSheet;

  /// No description provided for @flowQueueEdit.
  ///
  /// In en, this message translates to:
  /// **'Set the queue in front of this step'**
  String get flowQueueEdit;

  /// No description provided for @flowQueueShared.
  ///
  /// In en, this message translates to:
  /// **'One queue per workcenter: every step that feeds {target} waits in this one, in this study and in every other.'**
  String flowQueueShared(String target);

  /// No description provided for @flowQueueName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get flowQueueName;

  /// No description provided for @flowQueueType.
  ///
  /// In en, this message translates to:
  /// **'Queue type'**
  String get flowQueueType;

  /// No description provided for @flowQueueTypeHelp.
  ///
  /// In en, this message translates to:
  /// **'How the workcenter ahead picks the next order out of this queue. An untyped queue is a line nobody has given a rule to; the four rules are disciplines, and the map draws each one differently. The queue\'s caption on the map is this type and the workcenter it stands in front of.'**
  String get flowQueueTypeHelp;

  /// No description provided for @flowQueueStock.
  ///
  /// In en, this message translates to:
  /// **'What is standing here now'**
  String get flowQueueStock;

  /// No description provided for @queueTypeQueue.
  ///
  /// In en, this message translates to:
  /// **'Queue — a line, no rule'**
  String get queueTypeQueue;

  /// No description provided for @queueShortFifo.
  ///
  /// In en, this message translates to:
  /// **'FIFO'**
  String get queueShortFifo;

  /// No description provided for @queueShortLifo.
  ///
  /// In en, this message translates to:
  /// **'LIFO'**
  String get queueShortLifo;

  /// No description provided for @queueShortEarliestDueDate.
  ///
  /// In en, this message translates to:
  /// **'EDD'**
  String get queueShortEarliestDueDate;

  /// No description provided for @queueShortShortestProcessing.
  ///
  /// In en, this message translates to:
  /// **'SPT'**
  String get queueShortShortestProcessing;

  /// No description provided for @queueShortQueue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get queueShortQueue;

  /// No description provided for @queueTypeSupermarket.
  ///
  /// In en, this message translates to:
  /// **'Supermarket — not yet'**
  String get queueTypeSupermarket;

  /// No description provided for @flowBatchHelp.
  ///
  /// In en, this message translates to:
  /// **'How many pieces each box is costed for. Process times are per piece, so an order of ten occupies a workcenter ten times as long — which is what the simulation charges. Leave it blank to follow the orders this part actually has.'**
  String get flowBatchHelp;

  /// No description provided for @validationNumber.
  ///
  /// In en, this message translates to:
  /// **'Enter a number'**
  String get validationNumber;

  /// No description provided for @validationAboveZero.
  ///
  /// In en, this message translates to:
  /// **'Enter a number above zero'**
  String get validationAboveZero;

  /// No description provided for @simEmptySlotAwaitingMaterial.
  ///
  /// In en, this message translates to:
  /// **'Awaiting material'**
  String get simEmptySlotAwaitingMaterial;

  /// No description provided for @simEmptySlotWipCap.
  ///
  /// In en, this message translates to:
  /// **'WIP cap reached'**
  String get simEmptySlotWipCap;

  /// No description provided for @flowEndStockInbound.
  ///
  /// In en, this message translates to:
  /// **'Raw material stock'**
  String get flowEndStockInbound;

  /// No description provided for @flowEndStockOutbound.
  ///
  /// In en, this message translates to:
  /// **'Finished goods stock'**
  String get flowEndStockOutbound;

  /// No description provided for @flowEndStockQuantity.
  ///
  /// In en, this message translates to:
  /// **'Pieces standing here'**
  String get flowEndStockQuantity;

  /// No description provided for @flowEndStockHelp.
  ///
  /// In en, this message translates to:
  /// **'An observation of what is on the floor today, in pieces, shown as days through the takt of the period on screen. It counts towards the lead time and the days of stock, and nothing is dispatched out of it — orders are released on a takt, not pulled from a rack. Leave it blank if nobody has counted.'**
  String get flowEndStockHelp;

  /// No description provided for @flowEndStockNone.
  ///
  /// In en, this message translates to:
  /// **'Not counted'**
  String get flowEndStockNone;

  /// No description provided for @stepBalancedMark.
  ///
  /// In en, this message translates to:
  /// **'⇄'**
  String get stepBalancedMark;

  /// No description provided for @stepBalancedHelp.
  ///
  /// In en, this message translates to:
  /// **'Rebalanced across the {type} workcenters next to each other in this flow: each fills to its takt and the last takes the remainder, so changing the takt moves the split with no other edit. {measured} was measured here, and the demand table still holds it.'**
  String stepBalancedHelp(String type, String measured);

  /// No description provided for @stepRebalance.
  ///
  /// In en, this message translates to:
  /// **'Rebalance with adjacent like workcenters'**
  String get stepRebalance;

  /// No description provided for @stepRebalanceHelp.
  ///
  /// In en, this message translates to:
  /// **'Workcenters of the same type standing next to each other share their work: each fills to its takt and the last takes the remainder, so changing the takt moves the split with no other edit. Turn it off to pin this workcenter at what was measured on it.'**
  String get stepRebalanceHelp;

  /// No description provided for @stepRebalanceNoType.
  ///
  /// In en, this message translates to:
  /// **'{name} has no workcenter type, so nothing says it is like its neighbours.'**
  String stepRebalanceNoType(String name);

  /// No description provided for @stepRebalanceNoNeighbour.
  ///
  /// In en, this message translates to:
  /// **'No adjacent step shares the type {type}.'**
  String stepRebalanceNoNeighbour(String type);

  /// No description provided for @stepRebalanceNoWork.
  ///
  /// In en, this message translates to:
  /// **'This part has no time here, so the workcenter is not sharing work.'**
  String get stepRebalanceNoWork;

  /// No description provided for @stepRebalanceOn.
  ///
  /// In en, this message translates to:
  /// **'Sharing work with the adjacent {type} workcenters.'**
  String stepRebalanceOn(String type);

  /// No description provided for @simRunTakt.
  ///
  /// In en, this message translates to:
  /// **'Ran at {takt}'**
  String simRunTakt(String takt);

  /// No description provided for @simRunTaktChanges.
  ///
  /// In en, this message translates to:
  /// **'The takt changed on {date}, inside this run.'**
  String simRunTaktChanges(String date);

  /// No description provided for @simRunTaktMixed.
  ///
  /// In en, this message translates to:
  /// **'mixed'**
  String get simRunTaktMixed;

  /// No description provided for @flowTaktChanges.
  ///
  /// In en, this message translates to:
  /// **'Takt {from} → {to} on {date} — showing {shown}'**
  String flowTaktChanges(String from, String to, String date, String shown);

  /// No description provided for @simRunCadenceEnded.
  ///
  /// In en, this message translates to:
  /// **'{study} stopped opening orders on {date} — its takt schedule ends there, and {count} never opened.'**
  String simRunCadenceEnded(String study, String date, int count);

  /// No description provided for @settingsLanguageHelp.
  ///
  /// In en, this message translates to:
  /// **'Which language the app is drawn in. Follow the system uses your Windows display language.'**
  String get settingsLanguageHelp;

  /// No description provided for @settingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsTheme;

  /// No description provided for @settingsThemeHelp.
  ///
  /// In en, this message translates to:
  /// **'Whether the app is drawn light or dark. Follow the system uses your Windows app colour mode.'**
  String get settingsThemeHelp;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow the system'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @languageEn.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEn;

  /// No description provided for @languageEs.
  ///
  /// In en, this message translates to:
  /// **'Español'**
  String get languageEs;

  /// No description provided for @languagePt.
  ///
  /// In en, this message translates to:
  /// **'Português'**
  String get languagePt;

  /// No description provided for @stepRebalanceOnWithRework.
  ///
  /// In en, this message translates to:
  /// **'Sharing work with the adjacent {type} workcenters. Filled to {filled} of {capacity} — {rework}% rework means that much content uses one whole takt.'**
  String stepRebalanceOnWithRework(
    String type,
    String filled,
    String capacity,
    String rework,
  );

  /// No description provided for @stepRebalanceRemainder.
  ///
  /// In en, this message translates to:
  /// **'Sharing work with the adjacent {type} workcenters. They fill to their takt and this one takes what is left — {filled}, inside the {capacity} one takt holds.'**
  String stepRebalanceRemainder(String type, String filled, String capacity);

  /// No description provided for @stepRebalanceRemainderOver.
  ///
  /// In en, this message translates to:
  /// **'Sharing work with the adjacent {type} workcenters. They fill to their takt and this one takes what is left — {filled}, past the {capacity} one takt holds. The group needs more than its workcenters have.'**
  String stepRebalanceRemainderOver(
    String type,
    String filled,
    String capacity,
  );

  /// No description provided for @occupationView.
  ///
  /// In en, this message translates to:
  /// **'Occupation'**
  String get occupationView;

  /// No description provided for @occupationType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get occupationType;

  /// No description provided for @occupationLine.
  ///
  /// In en, this message translates to:
  /// **'Line'**
  String get occupationLine;

  /// No description provided for @occupationUngraphable.
  ///
  /// In en, this message translates to:
  /// **'This run was made before the app recorded what a month of a workcenter was worth, so it cannot be graphed. Run the simulation again to get a chart.'**
  String get occupationUngraphable;

  /// No description provided for @projectSettingsFloat.
  ///
  /// In en, this message translates to:
  /// **'Float thresholds'**
  String get projectSettingsFloat;

  /// No description provided for @projectSettingsFloatHelp.
  ///
  /// In en, this message translates to:
  /// **'Where the float matrix turns red and green. Between the two is amber.'**
  String get projectSettingsFloatHelp;

  /// No description provided for @projectFloatRed.
  ///
  /// In en, this message translates to:
  /// **'Red at or below (days)'**
  String get projectFloatRed;

  /// No description provided for @projectFloatGreen.
  ///
  /// In en, this message translates to:
  /// **'Green at or above (days)'**
  String get projectFloatGreen;

  /// No description provided for @projectFloatRedHelp.
  ///
  /// In en, this message translates to:
  /// **'An order with this much slack or less is drawn red. 0 is an order delivered on its need date, which is on time with none left; below 0 is late.'**
  String get projectFloatRedHelp;

  /// No description provided for @projectFloatGreenHelp.
  ///
  /// In en, this message translates to:
  /// **'An order with at least this much slack is drawn green.'**
  String get projectFloatGreenHelp;

  /// No description provided for @floatMatrixTitle.
  ///
  /// In en, this message translates to:
  /// **'Delivery float'**
  String get floatMatrixTitle;

  /// No description provided for @floatMatrixHelp.
  ///
  /// In en, this message translates to:
  /// **'Columns are the month of the order\'s need date, rows its rank in that month by need date. Cells are slack in days: 0 is delivered on the need date, positive is early, negative is late.'**
  String get floatMatrixHelp;

  /// No description provided for @floatMatrixUndelivered.
  ///
  /// In en, this message translates to:
  /// **'Never delivered'**
  String get floatMatrixUndelivered;

  /// No description provided for @floatMatrixEmpty.
  ///
  /// In en, this message translates to:
  /// **'No orders in this slice have a need date to place.'**
  String get floatMatrixEmpty;

  /// No description provided for @floatLegendRed.
  ///
  /// In en, this message translates to:
  /// **'{days} d or less'**
  String floatLegendRed(String days);

  /// No description provided for @floatLegendAmber.
  ///
  /// In en, this message translates to:
  /// **'Between {red} d and {green} d'**
  String floatLegendAmber(String red, String green);

  /// No description provided for @floatLegendGreen.
  ///
  /// In en, this message translates to:
  /// **'{days} d or more'**
  String floatLegendGreen(String days);

  /// No description provided for @simTabOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get simTabOverview;

  /// No description provided for @simTabPlan.
  ///
  /// In en, this message translates to:
  /// **'Production plan'**
  String get simTabPlan;

  /// No description provided for @simPlanByStudy.
  ///
  /// In en, this message translates to:
  /// **'By Study'**
  String get simPlanByStudy;

  /// No description provided for @simPlanCombined.
  ///
  /// In en, this message translates to:
  /// **'Combined'**
  String get simPlanCombined;

  /// No description provided for @simPlanStudy.
  ///
  /// In en, this message translates to:
  /// **'Study'**
  String get simPlanStudy;

  /// No description provided for @simPlanCell.
  ///
  /// In en, this message translates to:
  /// **'Cell'**
  String get simPlanCell;

  /// No description provided for @simPlanLine.
  ///
  /// In en, this message translates to:
  /// **'Line'**
  String get simPlanLine;

  /// No description provided for @simRunCovers.
  ///
  /// In en, this message translates to:
  /// **'Studies in this run'**
  String get simRunCovers;

  /// No description provided for @simRunCoversFiltered.
  ///
  /// In en, this message translates to:
  /// **'filtered out'**
  String get simRunCoversFiltered;

  /// No description provided for @simRunMade.
  ///
  /// In en, this message translates to:
  /// **'Run of {date}.'**
  String simRunMade(String date);

  /// No description provided for @simRunOrdersSpan.
  ///
  /// In en, this message translates to:
  /// **'Orders from {start} to {end}.'**
  String simRunOrdersSpan(String start, String end);

  /// No description provided for @simFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get simFilter;

  /// No description provided for @simFilterNothing.
  ///
  /// In en, this message translates to:
  /// **'All studies, all parts'**
  String get simFilterNothing;

  /// No description provided for @simFilterReset.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get simFilterReset;

  /// No description provided for @simFilterNoOrders.
  ///
  /// In en, this message translates to:
  /// **'No order matches this filter.'**
  String get simFilterNoOrders;

  /// No description provided for @simOnTimeOfAll.
  ///
  /// In en, this message translates to:
  /// **'of orders delivered on time'**
  String get simOnTimeOfAll;

  /// No description provided for @simOrdersLate.
  ///
  /// In en, this message translates to:
  /// **'{late, plural, =0{No order was late} =1{1 of {orders} orders was late} other{{late} of {orders} orders were late}}'**
  String simOrdersLate(int late, String orders);

  /// No description provided for @simSquares.
  ///
  /// In en, this message translates to:
  /// **'{orders} orders: {onTime} on time, {late} late'**
  String simSquares(String orders, String onTime, String late);

  /// No description provided for @simSquaresOnTime.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{On time, 1 order} other{On time, {count} orders}}'**
  String simSquaresOnTime(int count);

  /// No description provided for @simSquaresLate.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Late, 1 order} other{Late, {count} orders}}'**
  String simSquaresLate(int count);

  /// No description provided for @simSquaresScale.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{One square is one order.} other{One square is {count} orders.}}'**
  String simSquaresScale(int count);

  /// No description provided for @simBottleneckIs.
  ///
  /// In en, this message translates to:
  /// **'The bottleneck is {name}, at {occupation}.'**
  String simBottleneckIs(String name, String occupation);

  /// No description provided for @simOpenInGantt.
  ///
  /// In en, this message translates to:
  /// **'Open {name} in the Gantt'**
  String simOpenInGantt(String name);

  /// No description provided for @simSeeOccupation.
  ///
  /// In en, this message translates to:
  /// **'See occupation by month'**
  String get simSeeOccupation;

  /// No description provided for @simulationRunFinished.
  ///
  /// In en, this message translates to:
  /// **'The run has finished.'**
  String get simulationRunFinished;

  /// No description provided for @simulationStudiesNotReady.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 study is not ready to run} other{{count} studies are not ready to run}}'**
  String simulationStudiesNotReady(int count);

  /// No description provided for @occupationByWorkcenter.
  ///
  /// In en, this message translates to:
  /// **'Per Workcenter'**
  String get occupationByWorkcenter;

  /// No description provided for @occupationByLine.
  ///
  /// In en, this message translates to:
  /// **'Per Line'**
  String get occupationByLine;

  /// No description provided for @occupationByType.
  ///
  /// In en, this message translates to:
  /// **'Per Type'**
  String get occupationByType;

  /// No description provided for @occupationWorkcenterType.
  ///
  /// In en, this message translates to:
  /// **'Workcenter Type'**
  String get occupationWorkcenterType;

  /// No description provided for @occupationUntyped.
  ///
  /// In en, this message translates to:
  /// **'Untyped'**
  String get occupationUntyped;

  /// No description provided for @occupationUnitPercent.
  ///
  /// In en, this message translates to:
  /// **'%'**
  String get occupationUnitPercent;

  /// No description provided for @occupationUnitHours.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get occupationUnitHours;

  /// No description provided for @occupationUnitGap.
  ///
  /// In en, this message translates to:
  /// **'Gap'**
  String get occupationUnitGap;

  /// No description provided for @occupationWorkcenter.
  ///
  /// In en, this message translates to:
  /// **'Workcenter'**
  String get occupationWorkcenter;

  /// No description provided for @occupationAmberAbove.
  ///
  /// In en, this message translates to:
  /// **'Amber above'**
  String get occupationAmberAbove;

  /// No description provided for @occupationRedAbove.
  ///
  /// In en, this message translates to:
  /// **'Red above'**
  String get occupationRedAbove;

  /// No description provided for @occupationBands.
  ///
  /// In en, this message translates to:
  /// **'Where the Occupation grid turns amber and red. A workcenter asked for more hours than it has open is over by definition; the amber band is the room left for the changeover the next order brings.'**
  String get occupationBands;

  /// No description provided for @occupationProcess.
  ///
  /// In en, this message translates to:
  /// **'Process'**
  String get occupationProcess;

  /// No description provided for @occupationRework.
  ///
  /// In en, this message translates to:
  /// **'Rework'**
  String get occupationRework;

  /// No description provided for @occupationChangeover.
  ///
  /// In en, this message translates to:
  /// **'Changeover'**
  String get occupationChangeover;

  /// No description provided for @occupationOutsideFilter.
  ///
  /// In en, this message translates to:
  /// **'Outside the filter'**
  String get occupationOutsideFilter;

  /// No description provided for @occupationWorkcentersAggregated.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 workcenter aggregated} other{{count} workcenters aggregated}}'**
  String occupationWorkcentersAggregated(int count);

  /// No description provided for @occupationTipDemand.
  ///
  /// In en, this message translates to:
  /// **'Demand'**
  String get occupationTipDemand;

  /// No description provided for @occupationTipCapacity.
  ///
  /// In en, this message translates to:
  /// **'Capacity'**
  String get occupationTipCapacity;

  /// No description provided for @occupationHours.
  ///
  /// In en, this message translates to:
  /// **'{hours} h'**
  String occupationHours(Object hours);

  /// No description provided for @occupationTotal.
  ///
  /// In en, this message translates to:
  /// **'TOTAL'**
  String get occupationTotal;

  /// No description provided for @occupationAllMonths.
  ///
  /// In en, this message translates to:
  /// **'all months shown'**
  String get occupationAllMonths;

  /// No description provided for @floatAverage.
  ///
  /// In en, this message translates to:
  /// **'AVG'**
  String get floatAverage;

  /// No description provided for @floatAverageHelp.
  ///
  /// In en, this message translates to:
  /// **'{days} days of float on average.'**
  String floatAverageHelp(Object days);

  /// Shown above an empty Demand grid: how to fill it.
  ///
  /// In en, this message translates to:
  /// **'Type a value, or paste a block from Excel with Ctrl+V.'**
  String get demandPasteHint;

  /// Heading for the two Occupation grid thresholds.
  ///
  /// In en, this message translates to:
  /// **'Occupation bands'**
  String get occupationBandsTitle;

  /// No description provided for @documentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get documentsTitle;

  /// No description provided for @documentsNone.
  ///
  /// In en, this message translates to:
  /// **'No project open.'**
  String get documentsNone;

  /// No description provided for @documentsOpen.
  ///
  /// In en, this message translates to:
  /// **'Open…'**
  String get documentsOpen;

  /// No description provided for @documentsNew.
  ///
  /// In en, this message translates to:
  /// **'New project…'**
  String get documentsNew;

  /// No description provided for @documentsRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get documentsRecent;

  /// No description provided for @documentsIsOpen.
  ///
  /// In en, this message translates to:
  /// **'{name} is open'**
  String documentsIsOpen(String name);

  /// No description provided for @documentsGoToProject.
  ///
  /// In en, this message translates to:
  /// **'Go to project'**
  String get documentsGoToProject;

  /// No description provided for @documentsOpenNow.
  ///
  /// In en, this message translates to:
  /// **'Open now'**
  String get documentsOpenNow;

  /// No description provided for @documentsTakenHere.
  ///
  /// In en, this message translates to:
  /// **'This project is already open in FlowMap on this computer. If FlowMap closed unexpectedly, the project frees itself within five minutes.'**
  String get documentsTakenHere;

  /// No description provided for @documentsMissing.
  ///
  /// In en, this message translates to:
  /// **'Not found right now'**
  String get documentsMissing;

  /// No description provided for @documentsMissingHelp.
  ///
  /// In en, this message translates to:
  /// **'The file may be on a drive that is not connected. It has not been forgotten.'**
  String get documentsMissingHelp;

  /// No description provided for @documentsForget.
  ///
  /// In en, this message translates to:
  /// **'Remove from this list'**
  String get documentsForget;

  /// No description provided for @documentsClose.
  ///
  /// In en, this message translates to:
  /// **'Close project'**
  String get documentsClose;

  /// No description provided for @documentsSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved {time}'**
  String documentsSaved(String time);

  /// No description provided for @documentsSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get documentsSaving;

  /// No description provided for @documentsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save'**
  String get documentsSaveFailed;

  /// No description provided for @documentsSaveFailedHelp.
  ///
  /// In en, this message translates to:
  /// **'Your latest changes are not in the file, and closing the project now could lose them. Check that the drive is connected and that the folder has room and lets you add files.'**
  String get documentsSaveFailedHelp;

  /// No description provided for @documentsSaveConflict.
  ///
  /// In en, this message translates to:
  /// **'File changed elsewhere'**
  String get documentsSaveConflict;

  /// No description provided for @documentsSaveConflictHelp.
  ///
  /// In en, this message translates to:
  /// **'This project\'s file was replaced while it was open, so FlowMap is not saving over it. Your work is safe: closing the project keeps it as a separate copy beside the file.'**
  String get documentsSaveConflictHelp;

  /// No description provided for @documentsConflictKept.
  ///
  /// In en, this message translates to:
  /// **'The file had been replaced while the project was open, so your work was kept separately as {name}.'**
  String documentsConflictKept(String name);

  /// No description provided for @documentsTaken.
  ///
  /// In en, this message translates to:
  /// **'{who} has this project open'**
  String documentsTaken(String who);

  /// No description provided for @documentsTakenHelp.
  ///
  /// In en, this message translates to:
  /// **'Only one person can edit a project at a time. Try again in a few minutes, or ask them to close it.'**
  String get documentsTakenHelp;

  /// No description provided for @documentsConverted.
  ///
  /// In en, this message translates to:
  /// **'Your existing work is now a project file.'**
  String get documentsConverted;

  /// No description provided for @documentsOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'This file could not be opened'**
  String get documentsOpenFailed;

  /// No description provided for @documentsOriginalKept.
  ///
  /// In en, this message translates to:
  /// **'Something was missing from this project\'s file, so it now shows as “?” or what depended on it was left out. The file as it was is kept as {name}.'**
  String documentsOriginalKept(String name);

  /// No description provided for @documentsOriginalNotKept.
  ///
  /// In en, this message translates to:
  /// **'Your changes are not being saved. Something is missing from this project\'s file, and FlowMap could not keep a copy of it as it was. Check that its folder has room and lets you add files.'**
  String get documentsOriginalNotKept;

  /// No description provided for @documentsOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening {name}…'**
  String documentsOpening(String name);

  /// Under the bar that covers the window while a file is exported or imported
  ///
  /// In en, this message translates to:
  /// **'Working on the file…'**
  String get workingOnFile;

  /// No description provided for @documentsCurrentUnsaved.
  ///
  /// In en, this message translates to:
  /// **'The project that is open could not be saved, so it was kept open and nothing else was opened. Check that its folder is reachable, then try again.'**
  String get documentsCurrentUnsaved;

  /// Said after another project could not be opened, when the one that was open could not be shown again either
  ///
  /// In en, this message translates to:
  /// **'{name} had to be closed as well. Your work in it is saved: open it again to go on.'**
  String documentsClosedToo(String name);

  /// As documentsClosedToo, when the project's file could not take the work and a copy did
  ///
  /// In en, this message translates to:
  /// **'{name} had to be closed as well. Its file had been replaced while it was open, so your work was kept separately as {copy}: open that file to go on.'**
  String documentsClosedTooCopy(String name, String copy);

  /// No description provided for @resourcesNeedDocument.
  ///
  /// In en, this message translates to:
  /// **'Open a project to see its plant'**
  String get resourcesNeedDocument;

  /// No description provided for @resourcesNeedDocumentHelp.
  ///
  /// In en, this message translates to:
  /// **'Workcenters, cells, lines and shift patterns belong to a project, and travel inside its file.'**
  String get resourcesNeedDocumentHelp;

  /// No description provided for @resourcesNoWorkcenters.
  ///
  /// In en, this message translates to:
  /// **'Add your first workcenter'**
  String get resourcesNoWorkcenters;

  /// No description provided for @resourcesNoWorkcentersHelp.
  ///
  /// In en, this message translates to:
  /// **'A new project starts empty. Start with a production cell, then its lines and workcenters — or open an existing project and save a copy of it.'**
  String get resourcesNoWorkcentersHelp;

  /// No description provided for @documentsSaveAs.
  ///
  /// In en, this message translates to:
  /// **'Save a copy…'**
  String get documentsSaveAs;

  /// No description provided for @templatesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No templates yet'**
  String get templatesEmpty;

  /// No description provided for @templatesEmptyHelp.
  ///
  /// In en, this message translates to:
  /// **'Save a study as a template and it appears here. A template is one study’s flow, which you can apply to any project — its workcenters are matched by name, and anything missing is created.'**
  String get templatesEmptyHelp;

  /// No description provided for @templatesSaveStudy.
  ///
  /// In en, this message translates to:
  /// **'Save as template…'**
  String get templatesSaveStudy;

  /// No description provided for @templatesIncludeDemand.
  ///
  /// In en, this message translates to:
  /// **'Include demand parts and sequence'**
  String get templatesIncludeDemand;

  /// No description provided for @templatesSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved as a template'**
  String get templatesSaved;

  /// No description provided for @templatesSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The template could not be saved'**
  String get templatesSaveFailed;

  /// No description provided for @templatesApply.
  ///
  /// In en, this message translates to:
  /// **'Apply to this project'**
  String get templatesApply;

  /// No description provided for @templatesNeedDocument.
  ///
  /// In en, this message translates to:
  /// **'Open a project to apply a template'**
  String get templatesNeedDocument;

  /// No description provided for @templatesApplied.
  ///
  /// In en, this message translates to:
  /// **'Applied as {study}'**
  String templatesApplied(String study);

  /// No description provided for @templatesAppliedDetail.
  ///
  /// In en, this message translates to:
  /// **'{matched} matched, {created} created'**
  String templatesAppliedDetail(int matched, int created);

  /// No description provided for @templatesDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete template'**
  String get templatesDelete;

  /// No description provided for @templatesWithDemand.
  ///
  /// In en, this message translates to:
  /// **'with demand'**
  String get templatesWithDemand;

  /// No description provided for @templatesNoDemand.
  ///
  /// In en, this message translates to:
  /// **'flow only'**
  String get templatesNoDemand;

  /// No description provided for @templatesStepCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 step} other{{count} steps}}'**
  String templatesStepCount(int count);

  /// No description provided for @navScaleTooltip.
  ///
  /// In en, this message translates to:
  /// **'Interface scale'**
  String get navScaleTooltip;

  /// No description provided for @navAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get navAbout;

  /// No description provided for @settingsAboutHelp.
  ///
  /// In en, this message translates to:
  /// **'The build, the user guide, and where your files are'**
  String get settingsAboutHelp;

  /// No description provided for @aboutBuild.
  ///
  /// In en, this message translates to:
  /// **'Build'**
  String get aboutBuild;

  /// No description provided for @aboutCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get aboutCopy;

  /// No description provided for @aboutUnstamped.
  ///
  /// In en, this message translates to:
  /// **'This build was packaged without a version label, so exports from it cannot be traced back to a release.'**
  String get aboutUnstamped;

  /// No description provided for @aboutYourWork.
  ///
  /// In en, this message translates to:
  /// **'Your projects'**
  String get aboutYourWork;

  /// No description provided for @aboutYourWorkHelp.
  ///
  /// In en, this message translates to:
  /// **'Where new projects and templates are saved by default. You can keep them anywhere.'**
  String get aboutYourWorkHelp;

  /// No description provided for @aboutAppData.
  ///
  /// In en, this message translates to:
  /// **'FlowMap’s own files'**
  String get aboutAppData;

  /// No description provided for @aboutAppDataHelp.
  ///
  /// In en, this message translates to:
  /// **'Settings, the diagnostics log, and simulation results. Your projects are not here.'**
  String get aboutAppDataHelp;

  /// No description provided for @aboutDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get aboutDiagnostics;

  /// No description provided for @aboutOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open folder'**
  String get aboutOpenFolder;

  /// No description provided for @documentsExample.
  ///
  /// In en, this message translates to:
  /// **'Open the example'**
  String get documentsExample;

  /// No description provided for @documentsExampleHelp.
  ///
  /// In en, this message translates to:
  /// **'A sample plant, ready to simulate. It opens as your own copy, so nothing you change touches the original.'**
  String get documentsExampleHelp;

  /// No description provided for @documentsExampleFile.
  ///
  /// In en, this message translates to:
  /// **'FlowMap example.flowmap'**
  String get documentsExampleFile;

  /// No description provided for @aboutUserGuide.
  ///
  /// In en, this message translates to:
  /// **'User guide'**
  String get aboutUserGuide;

  /// No description provided for @startupOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening your data…'**
  String get startupOpening;

  /// No description provided for @startupOpeningHelp.
  ///
  /// In en, this message translates to:
  /// **'The first launch after an update can take a minute.'**
  String get startupOpeningHelp;

  /// No description provided for @startupFailed.
  ///
  /// In en, this message translates to:
  /// **'FlowMap could not open its data'**
  String get startupFailed;

  /// No description provided for @startupFailedHelp.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been deleted. Open the folder below and send the file log.txt to whoever gave you FlowMap.'**
  String get startupFailedHelp;

  /// No description provided for @startupFailedBackup.
  ///
  /// In en, this message translates to:
  /// **'A copy of your data from before this update is in the same folder: {file}.'**
  String startupFailedBackup(String file);

  /// No description provided for @startupCopyDetails.
  ///
  /// In en, this message translates to:
  /// **'Copy details'**
  String get startupCopyDetails;

  /// No description provided for @startupRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get startupRetry;

  /// No description provided for @aboutOpenLog.
  ///
  /// In en, this message translates to:
  /// **'Open log'**
  String get aboutOpenLog;

  /// No description provided for @plantMoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Move {project} to {plant}?'**
  String plantMoveTitle(String project, String plant);

  /// No description provided for @plantMoveMatched.
  ///
  /// In en, this message translates to:
  /// **'Found on {plant} by name: {names}'**
  String plantMoveMatched(String plant, String names);

  /// No description provided for @plantMoveCreated.
  ///
  /// In en, this message translates to:
  /// **'Not on {plant}, so copied there from {from}: {names}'**
  String plantMoveCreated(String plant, String from, String names);

  /// No description provided for @plantMoveNothingCreated.
  ///
  /// In en, this message translates to:
  /// **'{plant} already has every name this project uses, so nothing is copied.'**
  String plantMoveNothingCreated(String plant);

  /// No description provided for @plantMoveStudies.
  ///
  /// In en, this message translates to:
  /// **'Studies that move with it: {count}, with their hours, takt, queues and calendar exceptions. {from} is left as it is.'**
  String plantMoveStudies(String count, String from);

  /// No description provided for @plantMoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Move project'**
  String get plantMoveConfirm;

  /// No description provided for @plantMoveDone.
  ///
  /// In en, this message translates to:
  /// **'Moved to {plant}.'**
  String plantMoveDone(String plant);

  /// No description provided for @plantMoveFailed.
  ///
  /// In en, this message translates to:
  /// **'The project could not be moved, and nothing was changed.'**
  String get plantMoveFailed;

  /// No description provided for @stepPanelStep.
  ///
  /// In en, this message translates to:
  /// **'Step'**
  String get stepPanelStep;

  /// No description provided for @stepPanelNew.
  ///
  /// In en, this message translates to:
  /// **'New step'**
  String get stepPanelNew;

  /// No description provided for @stepPanelPlace.
  ///
  /// In en, this message translates to:
  /// **'Step {number} of {total}'**
  String stepPanelPlace(int number, int total);

  /// No description provided for @stepPanelBefore.
  ///
  /// In en, this message translates to:
  /// **'Before {step}'**
  String stepPanelBefore(String step);

  /// No description provided for @stepPanelPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous step'**
  String get stepPanelPrevious;

  /// No description provided for @stepPanelNext.
  ///
  /// In en, this message translates to:
  /// **'Next step'**
  String get stepPanelNext;

  /// No description provided for @stepPanelMore.
  ///
  /// In en, this message translates to:
  /// **'More for this step'**
  String get stepPanelMore;

  /// No description provided for @stepPanelClose.
  ///
  /// In en, this message translates to:
  /// **'Close panel'**
  String get stepPanelClose;

  /// No description provided for @stepPanelQueue.
  ///
  /// In en, this message translates to:
  /// **'Queue before {step}'**
  String stepPanelQueue(String step);

  /// No description provided for @stepPanelCalculated.
  ///
  /// In en, this message translates to:
  /// **'Calculated for {period}'**
  String stepPanelCalculated(String period);

  /// No description provided for @stepSave.
  ///
  /// In en, this message translates to:
  /// **'Save step'**
  String get stepSave;

  /// No description provided for @stepSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The step could not be saved, and nothing was changed. What you typed is still in the panel.'**
  String get stepSaveFailed;

  /// No description provided for @stepUnsavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Save the changes to {step}?'**
  String stepUnsavedTitle(String step);

  /// No description provided for @stepUnsavedBody.
  ///
  /// In en, this message translates to:
  /// **'They are not saved yet.'**
  String get stepUnsavedBody;

  /// No description provided for @stepUnsavedInvalid.
  ///
  /// In en, this message translates to:
  /// **'They are not saved yet, and cannot be until the fields marked in red are put right.'**
  String get stepUnsavedInvalid;

  /// No description provided for @stepUnsavedDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get stepUnsavedDiscard;

  /// No description provided for @stepUnsavedKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get stepUnsavedKeep;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es', 'pt'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'pt':
      return AppLocalizationsPt();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
