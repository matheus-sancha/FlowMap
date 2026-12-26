// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'FlowMap';

  @override
  String get navAllProjects => 'Todos los proyectos';

  @override
  String get navStudies => 'Estudios';

  @override
  String get navResults => 'Resultados';

  @override
  String navResultsOnTime(String percent) {
    return '$percent a tiempo';
  }

  @override
  String get navCompare => 'Comparar';

  @override
  String get sidebarCollapse => 'Contraer la barra lateral';

  @override
  String get sidebarExpand => 'Expandir la barra lateral';

  @override
  String get sidebarWidth => 'Ancho de la barra lateral';

  @override
  String get navTemplates => 'Plantillas de estudio';

  @override
  String get navResources => 'Recursos';

  @override
  String get navSettings => 'Ajustes';

  @override
  String get actionEdit => 'Editar';

  @override
  String get actionDelete => 'Eliminar';

  @override
  String get actionArchive => 'Archivar';

  @override
  String get actionRestore => 'Restaurar';

  @override
  String get actionSave => 'Guardar';

  @override
  String get actionCancel => 'Cancelar';

  @override
  String get actionDuplicate => 'Duplicar';

  @override
  String get actionRename => 'Renombrar';

  @override
  String get fieldName => 'Nombre';

  @override
  String get fieldNotes => 'Notas';

  @override
  String get fieldStart => 'Inicio';

  @override
  String get fieldEnd => 'Fin';

  @override
  String get validationRequired => 'Obligatorio';

  @override
  String get validationNameTaken => 'Ese nombre ya está en uso aquí';

  @override
  String get resourcesTitle => 'Recursos';

  @override
  String get resourcesEmpty =>
      'Aún no hay planta. Crea una para empezar a construir estudios.';

  @override
  String get resourcesShowArchived => 'Mostrar archivados';

  @override
  String get resourcesArchivedBadge => 'Archivado';

  @override
  String get plant => 'Planta';

  @override
  String get plantNew => 'Nueva Planta';

  @override
  String get productionCell => 'Célula de producción';

  @override
  String get productionCells => 'Células de producción';

  @override
  String get productionCellNew => 'Nueva Célula de Producción';

  @override
  String get productionLine => 'Línea de producción';

  @override
  String get productionLines => 'Líneas de producción';

  @override
  String get productionLineNew => 'Nueva Línea de Producción';

  @override
  String get workcenter => 'Centro de trabajo';

  @override
  String get studyTabCapacity => 'Capacidad';

  @override
  String get exceptionsScope =>
      'Se aplica a todo el proyecto — a todos sus estudios.';

  @override
  String get projectSettings => 'Ajustes del proyecto';

  @override
  String get projectMenu => 'Menú del proyecto';

  @override
  String get projectCalendarExceptions => 'Excepciones de calendario';

  @override
  String get projectSettingsIdentity => 'Identidad';

  @override
  String get projectPatternHelp =>
      'El patrón de turnos del que cada centro de trabajo de este proyecto lee sus horas abiertas. Cambiarlo recalcula el horario de todos los centros de trabajo, y toda cifra derivada de ellos.';

  @override
  String get calendarExceptions => 'Excepciones';

  @override
  String get schedulesTaktScope =>
      'compartido por todos los estudios de esta línea';

  @override
  String get schedulesWorkcentersScope => 'el flujo de este estudio';

  @override
  String get workcenters => 'Centros de trabajo';

  @override
  String get workcenterNew => 'Nuevo Centro de Trabajo';

  @override
  String get workcenterType => 'Tipo de centro de trabajo';

  @override
  String get workcenterTypes => 'Tipos de centro de trabajo';

  @override
  String get workcenterTypeNew => 'Nuevo tipo de centro de trabajo';

  @override
  String get workcenterLines => 'Se muestra bajo estas líneas';

  @override
  String get workcenterLinesHelp =>
      'Solo organizativo. Cualquier estudio de cualquier línea puede usar este centro de trabajo marque lo que marque, y un centro de trabajo que sirve a dos líneas va bajo las dos.';

  @override
  String get workcenterNoLines =>
      'Esta planta aún no tiene líneas de producción.';

  @override
  String workcenterOnLines(String count) {
    return 'en $count líneas';
  }

  @override
  String workcenterRemoveFromLine(String line) {
    return 'Quitar de $line';
  }

  @override
  String get workcenterDeleteBody =>
      'Esto elimina el centro de trabajo de la planta, no solo de esta línea. Sus horarios se van con él.';

  @override
  String get workcenterTypeIcon => 'Icono';

  @override
  String get workcenterTypeLabourPaced => 'Los Operarios Marcan el Ritmo';

  @override
  String get workcenterCapacityType =>
      'Tipo de Capacidad del Centro de Trabajo';

  @override
  String get workcenterCapacityMachine => 'Ritmo de Máquina';

  @override
  String get workcenterCapacityOperator => 'Ritmo de Operario';

  @override
  String get workcenterTypeLabourPacedHelp =>
      'Ritmo de Máquina: la máquina va a su propio ritmo esté quien esté delante y el equipo solo abre el turno — un segundo operario en un CNC no duplica su producción. Ritmo de Operario: un banco, una cabina o una mesa de inspección, donde el equipo del turno es la capacidad. Los tiempos de proceso se introducen como el trabajo de un operario en ambos casos. La preparación y el desmontaje no: duran el tiempo introducido haya las personas que haya en el turno, y ocupan a todo el equipo mientras duran.';

  @override
  String get workcenterTypeNone => 'Sin icono';

  @override
  String get workcenterTypeEdit => 'Tipo de centro de trabajo';

  @override
  String get iconMachining => 'Mecanizado';

  @override
  String get iconLathe => 'Torno';

  @override
  String get iconMilling => 'Fresado';

  @override
  String get iconDrilling => 'Taladrado';

  @override
  String get iconGrinding => 'Rectificado';

  @override
  String get iconCutting => 'Corte';

  @override
  String get iconBending => 'Plegado';

  @override
  String get iconPress => 'Prensa';

  @override
  String get iconWelding => 'Soldadura';

  @override
  String get iconCladding => 'Recubrimiento';

  @override
  String get iconHeatTreatment => 'Tratamiento térmico';

  @override
  String get iconCoating => 'Capa';

  @override
  String get iconPainting => 'Pintura';

  @override
  String get iconCleaning => 'Limpieza';

  @override
  String get iconAssembly => 'Montaje';

  @override
  String get iconRobot => 'Robot';

  @override
  String get iconConveyor => 'Transportador';

  @override
  String get iconInspection => 'Inspección';

  @override
  String get iconTesting => 'Ensayo';

  @override
  String get iconMeasuring => 'Medición';

  @override
  String get iconPacking => 'Embalaje';

  @override
  String get iconStorage => 'Almacén';

  @override
  String get workcenterPool => 'Pool de centros de trabajo';

  @override
  String get workcenterPools => 'Pools de centros de trabajo';

  @override
  String get workcenterPoolNew => 'Nuevo Pool';

  @override
  String get workcenterPoolMembers => 'Miembros';

  @override
  String get workcenterPoolEmpty =>
      'Un pool necesita al menos un centro de trabajo.';

  @override
  String get shiftPattern => 'Patrón de turnos';

  @override
  String get shiftPatterns => 'Patrones de turnos';

  @override
  String get shiftPatternNew => 'Nuevo patrón de turnos';

  @override
  String get shiftPatternCycle => 'Ciclo';

  @override
  String get shiftPatternCycleFixedWeekly => 'Semanal Fijo';

  @override
  String get shiftPatternCycleRotating => 'Rotativo (Continuo)';

  @override
  String get shiftPatternWorkingDays => 'Días laborables base';

  @override
  String get shiftPatternShifts => 'Turnos';

  @override
  String get shiftPatternShiftNew => 'Añadir Turno';

  @override
  String get shiftPatternNoShifts => 'Un patrón necesita al menos un turno.';

  @override
  String get shiftLabel => 'Etiqueta';

  @override
  String get shiftStart => 'Inicio';

  @override
  String get shiftEnd => 'Fin';

  @override
  String get weekdayMon => 'Lun';

  @override
  String get weekdayTue => 'Mar';

  @override
  String get weekdayWed => 'Mié';

  @override
  String get weekdayThu => 'Jue';

  @override
  String get weekdayFri => 'Vie';

  @override
  String get weekdaySat => 'Sáb';

  @override
  String get weekdaySun => 'Dom';

  @override
  String confirmDeleteTitle(String name) {
    return '¿Eliminar $name?';
  }

  @override
  String get confirmDeleteBody => 'Esto no se puede deshacer.';

  @override
  String get settingsLanguage => 'Idioma';

  @override
  String get settingsLanguageSystem => 'Seguir el sistema';

  @override
  String get settingsDateFormat => 'Formato de fecha';

  @override
  String get comingSoon => 'Próximamente';

  @override
  String get valueNone => 'Ninguno';

  @override
  String get workcenterAddExisting => 'Añadir Existente';

  @override
  String get workcenterNoneToAdd =>
      'Todos los centros de trabajo de esta planta ya están en esta línea.';

  @override
  String get workcenterTypeUnset => 'Sin tipo';

  @override
  String get workcenterTypeDeleteBody =>
      'Los centros de trabajo que usan este tipo siguen funcionando; su tipo queda vacío.';

  @override
  String get workcenterPoolNoCandidates =>
      'Esta planta aún no tiene centros de trabajo.';

  @override
  String get resourcesUnassigned => 'Fuera de línea';

  @override
  String get resourcesUnassignedHelp =>
      'Centros de trabajo que pertenecen a la planta pero no están bajo una línea de producción.';

  @override
  String get shiftPatternRotatingHelp =>
      'Opera todos los días. Los turnos son ventanas horarias, no cuadrillas — cuatro cuadrillas rotando en dos ventanas de 12 horas son dos turnos aquí, porque la capacidad viene de las ventanas cubiertas.';

  @override
  String get shiftPatternEveryDay => 'Todos los días';

  @override
  String get shiftPatternNoWorkingDays => 'Sin días laborables';

  @override
  String shiftPatternOpenPerDay(String duration) {
    return 'Abierto $duration/día';
  }

  @override
  String get shiftBreakMinutes => 'Descanso (min)';

  @override
  String shiftBreakOf(String duration) {
    return 'Descanso $duration';
  }

  @override
  String get projectNew => 'Nuevo Proyecto';

  @override
  String get projectsEmpty => 'Aún no hay proyectos.';

  @override
  String get projectMissing => 'Ese proyecto ya no existe.';

  @override
  String get projectNeedsPlant =>
      'Crea una planta en Recursos antes de iniciar un proyecto.';

  @override
  String get projectPlantHelp =>
      'La planta en la que corren los estudios de este proyecto. Elegir otra traslada todo el proyecto: los centros de trabajo, grupos, células y líneas se buscan por nombre, y lo que falte se copia. La planta que deja no cambia.';

  @override
  String get projectDeleteBody =>
      'Sus estudios, programaciones y flujos se van con él. Esto no se puede deshacer.';

  @override
  String get study => 'Estudio';

  @override
  String get studyNew => 'Nuevo Estudio';

  @override
  String get studiesEmpty => 'Aún no hay estudios en este proyecto.';

  @override
  String get studyNameHint => 'Situación actual';

  @override
  String get studyNeedsLine => 'Esta planta aún no tiene líneas de producción.';

  @override
  String get studyLineHelp =>
      'Un estudio pertenece a una línea. Varios estudios de la misma línea son escenarios; solo uno puede seleccionarse para la simulación.';

  @override
  String get studyDeleteBody =>
      'Su flujo y sus anotaciones se van con él. Esto no se puede deshacer.';

  @override
  String studyActions(String name) {
    return 'Acciones de $name';
  }

  @override
  String get studyInRun => 'Incluido en la simulación';

  @override
  String get studyTabSettings => 'Ajustes del estudio';

  @override
  String get studyTabTakt => 'Takt del flujo';

  @override
  String get studySettingsIdentity => 'Identidad';

  @override
  String get studySettingsInRuns => 'Ajustes de simulación';

  @override
  String get studyName => 'Nombre';

  @override
  String get studyLine => 'Línea de producción';

  @override
  String get studyIncludeInRuns => 'Incluir en la simulación';

  @override
  String get studyIncludeInRunsHelp =>
      'Una corrida toma todos los estudios incluidos a la vez, compitiendo por la misma planta.';

  @override
  String get studyWipCap => 'Límite de WIP';

  @override
  String get studyWipCapUnlimited => 'Sin límite';

  @override
  String get studyWipCapHelp =>
      'El máximo de pedidos que este estudio puede tener en el flujo a la vez. Una liberación espera a que algo termine, que es lo que hace que el flujo se jale en vez de empujarse. En blanco es sin límite.';

  @override
  String get studyTabFlow => 'Flujo';

  @override
  String get studyTabDemand => 'Demanda';

  @override
  String get studyTabSummary => 'Resumen';

  @override
  String get actionMoveUp => 'Subir';

  @override
  String get actionMoveDown => 'Bajar';

  @override
  String get validationNotADuration => 'No es un tiempo';

  @override
  String get validationNotADate => 'No es una fecha';

  @override
  String get validationPositiveNumber => 'Un número mayor que cero';

  @override
  String get validationUnknownUnit =>
      'No es una unidad — prueba días, horas, min o s';

  @override
  String get validationNotAPercentage => 'Un porcentaje entre 0 y 100';

  @override
  String get validationPositiveWhole => 'Un número entero mayor que cero';

  @override
  String get validationUnknownPart =>
      'No hay ninguna pieza con ese número en este estudio';

  @override
  String get stepProblemNoProcessTime =>
      'Esta pieza no tiene tiempo de proceso aquí.';

  @override
  String get stepEquivalence => 'Equivalente';

  @override
  String get footerEquivalence => 'Equivalente';

  @override
  String get footerEquivalenceHelp =>
      'El tiempo de proceso de esta pieza en todo el flujo dividido por el del equivalente de flujo. 1,13 significa que consume 1,13 takts de la capacidad de la línea. Solo trabajo: los cambios de formato no se cuentan.';

  @override
  String get flowSourceNeedsDemand =>
      'Necesita al menos una pieza en la pestaña Demanda';

  @override
  String get mm3 => 'MM3';

  @override
  String get mm3Column => 'MM3';

  @override
  String get mm3Scope => 'Medido sobre';

  @override
  String get mm3WholeFlow => 'Todo el flujo';

  @override
  String get mm3Smoothness => 'Desviación media';

  @override
  String get mm3SmoothnessHelp =>
      'Qué tan lejos de 1,0 queda la media móvil en promedio. 1,0 es un takt de la capacidad del alcance por pedido, es decir una secuencia perfectamente nivelada.';

  @override
  String get mm3SlotLoad => 'Carga del hueco';

  @override
  String get mm3NoSequence => 'Aún no hay pedidos en la secuencia.';

  @override
  String get mm3NotMeasurable =>
      'Nada que medir todavía: las piezas de esta secuencia no tienen tiempos de proceso en este alcance.';

  @override
  String get mm3Help =>
      'Una media móvil centrada de tres sobre la secuencia, vacía en ambos extremos.';

  @override
  String get summaryOccupation => 'Ocupación por centro de trabajo';

  @override
  String get summaryDemandTakt => 'Takt de demanda';

  @override
  String get summaryRequired => 'Requerido';

  @override
  String get summaryAvailable => 'Disponible';

  @override
  String get summaryOperatorsAllocated => 'Operarios asignados';

  @override
  String get summaryOperatorsNeeded => 'Operarios necesarios';

  @override
  String get summaryNoSteps =>
      'Este flujo aún no tiene pasos de proceso asignados.';

  @override
  String get summaryNothingToRank =>
      'Nada que clasificar todavía: ningún paso tiene horario y demanda a la vez.';

  @override
  String get summaryOverloaded =>
      'Por encima del 100 %: este centro de trabajo no puede con ello, se ordene como se ordene la secuencia.';

  @override
  String get summaryWithinCapacity => 'Dentro de la capacidad de este periodo.';

  @override
  String get summaryNoDemandTakt =>
      'Aún no hay takt de demanda: hace falta un centro de trabajo con horas y pedidos con fecha en este periodo.';

  @override
  String summaryBottleneck(String name, String occupation) {
    return 'Cuello de botella: $name al $occupation';
  }

  @override
  String summaryOrdersDue(String count) {
    return '$count pedidos requeridos';
  }

  @override
  String summaryVisitsHelp(String count) {
    return 'El flujo pasa $count veces por este centro de trabajo, y cada visita lo carga.';
  }

  @override
  String summaryMissingTimes(String count) {
    return '$count piezas requeridas aquí no tienen tiempo de proceso, así que las horas requeridas se quedan cortas.';
  }

  @override
  String summaryRequiredHelp(
    String work,
    String changeovers,
    String changeover,
  ) {
    return '$work de tiempo de proceso más $changeovers cambios por $changeover.';
  }

  @override
  String summaryOccupationHelp(
    String occupation,
    String required,
    String available,
  ) {
    return '$occupation = $required requeridas sobre $available disponibles.';
  }

  @override
  String get summaryOperatorHoursHelp =>
      'En horas-operario donde los operarios marcan el ritmo: ahí, cada hora abierta cuenta una vez por persona en el turno, y un cambio ocupa a todo el equipo.';

  @override
  String summaryPaceSetter(String name, String available) {
    return 'Medido en $name, el centro de trabajo más cargado, que tiene $available disponibles este periodo.';
  }

  @override
  String get summaryPaceSetterClock =>
      'Es tiempo de reloj, no las horas-operario de su fila de abajo, porque un takt es el tiempo entre dos pedidos.';

  @override
  String get summaryPaceSetterOneMachine =>
      'Es el tiempo de una sola máquina: su fila de abajo suma varias, y el takt configurado también es el de una.';

  @override
  String get summaryTaktConfigured => 'Takt configurado';

  @override
  String get summaryTaktConfiguredHelp =>
      'El takt al que está configurada esta línea, resuelto en el centro de trabajo que marca el ritmo.';

  @override
  String get summaryTaktRaw => 'Takt de demanda bruto';

  @override
  String summaryTaktRawHelp(String orders) {
    return 'Tiempo disponible sobre $orders pedidos requeridos. Lo que espera un visitante.';
  }

  @override
  String get summaryTaktAdjusted => 'Takt de demanda ajustado por equivalencia';

  @override
  String summaryTaktAdjustedHelp(String equivalents) {
    return 'Tiempo disponible sobre $equivalents equivalentes de pieza requeridos. Lo que de verdad importa con una mezcla variada: un pedido que vale dos takts cuenta doble.';
  }

  @override
  String get actionImport => 'Importar';

  @override
  String importTitle(String file) {
    return 'Importar desde $file';
  }

  @override
  String get importSheet => 'Hoja';

  @override
  String get importMapping => 'Sus columnas a las nuestras';

  @override
  String get importNotMapped => 'Sin asignar';

  @override
  String importColumnNumber(String n) {
    return 'Columna $n';
  }

  @override
  String importUnmapped(String columns) {
    return 'No se encontró nada para: $columns. Esos valores se quedarán como están.';
  }

  @override
  String get importPreview => 'Lo que va a entrar';

  @override
  String importCountOk(String count) {
    return '$count filas listas';
  }

  @override
  String importCountSkipped(String count) {
    return '$count omitidas';
  }

  @override
  String importCountWarned(String count) {
    return '$count para revisar';
  }

  @override
  String importPreviewTruncated(String count) {
    return 'y $count filas más';
  }

  @override
  String importAccept(String count) {
    return 'Importar $count Filas';
  }

  @override
  String importDone(String count) {
    return 'Se importaron $count filas.';
  }

  @override
  String importFailed(String error) {
    return 'No se importó nada: $error';
  }

  @override
  String importUnreadable(String error) {
    return 'No se pudo leer el archivo: $error';
  }

  @override
  String get importUnreadableType =>
      'solo se pueden importar archivos .xlsx, .csv y .txt.';

  @override
  String get importUnreadableNotWorkbook =>
      'no es un libro .xlsx. Si es un archivo .xls antiguo o tiene contraseña, guárdelo primero como .xlsx sin contraseña.';

  @override
  String get importUnreadableDamaged =>
      'el libro está dañado o incompleto. Ábralo en su programa de hojas de cálculo y guárdelo de nuevo.';

  @override
  String get importUnreadableTooLarge =>
      'el libro es demasiado grande. Guarde una copia que tenga solo la hoja que quiere importar.';

  @override
  String get importEmpty =>
      'Ese archivo no tiene filas debajo de una fila de encabezado.';

  @override
  String get importIssueMissingPart => 'Sin número de pieza';

  @override
  String get importIssueDuplicatePart =>
      'Esta pieza aparece dos veces en el archivo';

  @override
  String get importIssueNeedBeforeMaterial =>
      'Requerida antes de que llegue su material';

  @override
  String get fieldNote => 'Nota';

  @override
  String get exceptions => 'Excepciones de calendario';

  @override
  String get exceptionNew => 'Nueva Excepción';

  @override
  String get exceptionsEmpty =>
      'Ninguna. La planta sigue su patrón de turnos todos los días laborables.';

  @override
  String get exceptionsHelp =>
      'Festivos, paradas y horas extra. Gana el alcance más específico, así que una parada de toda la planta puede anularse abriendo un centro de trabajo ese sábado.';

  @override
  String get exceptionKindNonWorking => 'Cerrado';

  @override
  String get exceptionKindExtraWorking => 'Horas Extra';

  @override
  String get exceptionScope => 'Se aplica a';

  @override
  String get exceptionScopePlant => 'Toda la planta';

  @override
  String get exceptionScopeHelp =>
      'Se puede elegir un grupo en Centro de trabajo; se guarda como una excepción por miembro.';

  @override
  String get exceptionOperatorsHelp =>
      'Quién está en cada turno ese día. Un cero cierra ese turno.';

  @override
  String get exceptionDeleteTitle => '¿Eliminar esta excepción?';

  @override
  String get flowEndpointRename => 'Renombrar extremo';

  @override
  String get demandProject => 'Proyecto';

  @override
  String get demandDeleteAll => 'Eliminar Todos los Pedidos';

  @override
  String get demandDeleteAllBody =>
      'Se van todos los pedidos de la secuencia. Las piezas y sus tiempos de proceso se quedan.';

  @override
  String get stepCycleTime => 'C/T de takt';

  @override
  String get demandParts => 'Piezas';

  @override
  String get demandSequence => 'Secuencia';

  @override
  String get demandPartNumber => 'Número de pieza';

  @override
  String get demandDescription => 'Descripción';

  @override
  String get demandTotal => 'Total';

  @override
  String get demandBatchSize => 'Tamaño de lote';

  @override
  String get demandBatchNumber => 'N.º de lote';

  @override
  String get demandBatchNumberHelp =>
      'Tu propio identificador para este lote de esta pieza — como lo llame el papeleo. Texto libre: nada lo usa para emparejar, se permiten repetidos y puede quedar vacío. Aparece en el plan de producción para que una orden impresa se encuentre en tu sistema.';

  @override
  String get demandNeedDate => 'Fecha requerida';

  @override
  String get demandMaterialDate => 'Fecha de material';

  @override
  String get demandMaterialDateHelp => 'opcional';

  @override
  String get demandUnbound => 'sin asignar';

  @override
  String get demandTimesHelp =>
      'Por pieza. Escriba 30:00:00, 1.5h, 90min o 2d; un número sin unidad se lee como horas. Deje la celda vacía si la pieza no pasa por ese paso.';

  @override
  String get demandSequenceHelp =>
      'El orden en que la planta va a fabricar. Nada lo reordena salvo usted.';

  @override
  String get demandNoSteps =>
      'Este flujo aún no tiene pasos de proceso, así que no hay contra qué costear una pieza.';

  @override
  String get demandNeedsPart => 'Agregue una pieza antes de agregar pedidos.';

  @override
  String get demandPartDeleteBody =>
      'Sus tiempos de proceso se van con ella, y todos sus pedidos salen de la secuencia.';

  @override
  String get takt => 'Takt';

  @override
  String get taktUnit => 'Unidad';

  @override
  String get taktPeriodDeleteTitle => '¿Eliminar este periodo de takt?';

  @override
  String get unitDays => 'días';

  @override
  String get unitHours => 'horas';

  @override
  String get unitMinutes => 'minutos';

  @override
  String get unitSeconds => 'segundos';

  @override
  String get unitDaysShort => 'd';

  @override
  String get unitHoursShort => 'h';

  @override
  String get unitMinutesShort => 'min';

  @override
  String get unitSecondsShort => 's';

  @override
  String get schedulePeriodDeleteTitle =>
      '¿Eliminar este periodo de programación?';

  @override
  String get scheduleShifts => 'Turnos';

  @override
  String get scheduleOperatorsPerShift => 'Operarios por turno';

  @override
  String get scheduleOperatorsHelp =>
      'Cuántas personas hay en cada turno. Un cero cierra ese turno. Si más personas terminan antes es una propiedad del tipo del centro de trabajo, no de este número: activa “Los Operarios Marcan el Ritmo” en Recursos › Tipos de centro de trabajo, o el equipo solo abre el turno.';

  @override
  String get availability => 'Disponibilidad';

  @override
  String get rework => 'Retrabajo';

  @override
  String get occupation => 'Ocupación';

  @override
  String get workcentersTabEmpty =>
      'Añade pasos al flujo para programar aquí sus centros de trabajo.';

  @override
  String workcentersTabPattern(String shifts) {
    return 'Patrón de turnos: $shifts';
  }

  @override
  String get scheduleIssueEmpty =>
      'No hay periodos definidos. Nada aquí puede calcularse hasta que haya al menos uno.';

  @override
  String scheduleIssueOverlap(String from, String to) {
    return 'Dos periodos cubren $from hasta $to.';
  }

  @override
  String scheduleIssueGap(String from, String to) {
    return 'Ningún periodo cubre $from hasta $to.';
  }

  @override
  String scheduleIssueInverted(String from, String to) {
    return 'Un periodo termina ($to) antes de empezar ($from).';
  }

  @override
  String get periodPrevious => 'Periodo anterior';

  @override
  String get periodNext => 'Periodo siguiente';

  @override
  String get periodMonth => 'Mes';

  @override
  String get periodQuarterly => 'Trimestre';

  @override
  String get periodSemesterly => 'Semestre';

  @override
  String get periodYearly => 'Año';

  @override
  String periodQuarter(String quarter, String year) {
    return 'T$quarter $year';
  }

  @override
  String periodSemester(String half, String year) {
    return 'S$half $year';
  }

  @override
  String get periodVariesHelp =>
      'El takt o la dotación cambian dentro de este periodo. El mapa muestra el estado de su primer día.';

  @override
  String get footerTaktHelp =>
      'El ritmo de la línea de producción en este periodo — un pedido sale de la línea cada takt.';

  @override
  String get footerProcessTimeHelp =>
      'La suma del tiempo de proceso de todos los pasos. Solo tiempo que añade valor; la espera no cuenta.';

  @override
  String get footerLeadTimeHelp =>
      'Tiempo de proceso más todas las esperas entre pasos — lo que tarda una orden en cruzar el flujo.';

  @override
  String get footerPceHelp =>
      'Eficiencia del ciclo de proceso: tiempo de proceso ÷ lead time. La parte del tiempo transcurrido que añade valor.';

  @override
  String get flowSourceEquivalent => 'Equivalente del flujo';

  @override
  String get flowSourceSinglePart => 'Una pieza (requiere demanda)';

  @override
  String get flowSourceWeighted =>
      'Todas las variantes, ponderadas (requiere demanda)';

  @override
  String get exportPdf => 'Exportar PDF';

  @override
  String get flowShowing => 'Mostrando';

  @override
  String get flowSupplier => 'Proveedor';

  @override
  String get flowCustomer => 'Cliente';

  @override
  String get flowFitToScreen => 'Ajustar a la Pantalla';

  @override
  String get flowZoomIn => 'Acercar';

  @override
  String get flowZoomOut => 'Alejar';

  @override
  String get flowAddStep => 'Agregar paso';

  @override
  String flowInsertBefore(String step) {
    return 'Insertar un paso antes de $step';
  }

  @override
  String get stepProcessTimeShort => 'C/T';

  @override
  String get stepChangeoverShort => 'C/O';

  @override
  String get availabilityShort => 'Disp.';

  @override
  String get occupationShort => 'Ocup.';

  @override
  String get flowLadderWaiting => 'Espera';

  @override
  String get flowLadderWorking => 'Proceso';

  @override
  String get flowStepTarget => 'Centro de trabajo o pool';

  @override
  String get flowStepTargetHelp =>
      'Un paso se ejecuta exactamente en uno. Un pool envía cada orden al miembro que se libere primero.';

  @override
  String get flowNodeNotes => 'Notas';

  @override
  String get flowMoveLeft => 'Mover antes';

  @override
  String get flowMoveRight => 'Mover después';

  @override
  String get flowDeleteNodeTitle => '¿Quitar este nodo del flujo?';

  @override
  String get stepProcessTime => 'Tiempo de proceso';

  @override
  String get stepSetup => 'Preparación';

  @override
  String get stepTeardown => 'Desmontaje';

  @override
  String get stepSetupHelp =>
      'Preparar el centro de trabajo para una orden, en horas en que se puede usar, como los tiempos de proceso. Con un 80% de disponibilidad, 1 hora ocupa 1 hora y 15 minutos de reloj.';

  @override
  String get stepTeardownHelp =>
      'Desmontar el centro de trabajo después de una orden. Se cobra junto con la preparación de la orden siguiente, porque si hace falta depende de lo que venga después.';

  @override
  String get stepSamePart => 'Misma pieza';

  @override
  String get stepSamePartHelp =>
      'Qué parte de la preparación y el desmontaje se sigue cobrando cuando la orden anterior era de la misma pieza. 0% hace gratis una repetición; 100% significa que agrupar no ahorra nada.';

  @override
  String get stepChangeover => 'Cambio de formato';

  @override
  String get laneCapacity => 'Capacidad del carril (órdenes)';

  @override
  String get laneCapacityHelp =>
      'Cuántas órdenes caben aquí. Déjalo vacío para ilimitado. Cuando está lleno, el centro de trabajo anterior no puede dejar la orden terminada y se detiene, que es como la congestión sube por la línea. Distinto de las piezas de arriba: esa cifra es lo que hay hoy, esta es lo que permite el suelo.';

  @override
  String get workcenterParallelCapacity => 'Órdenes a la vez';

  @override
  String get workcenterParallelCapacityHelp =>
      'Cuántas órdenes procesa este centro de trabajo en paralelo. Uno es una sola máquina. Más de uno son unidades independientes, cada una con sus propios cambios de referencia — y el doble de capacidad en todo lo que se mide, salvo donde los operarios marcan el ritmo: allí la capacidad es el equipo. Usa un pool cuando las máquinas sean realmente separadas y quieras ver cuál hizo qué.';

  @override
  String get studyStartBuffer => 'Margen de inicio (días naturales)';

  @override
  String get studyStartBufferHelp =>
      'Margen adicional antes del inicio calculado. Una simulación empieza en la fecha de necesidad de la primera orden, menos su lead time teórico, menos esto. Días naturales, porque los retrasos ocurren esté la planta abierta o no.';

  @override
  String get studyPaceSetter => 'Marcapasos';

  @override
  String get studyPaceSetterHelp =>
      'El centro de trabajo cuyo reloj marca la cadencia de liberación, y cuyo carril decide cuándo puede entrar otra orden. Déjalo en automático para usar el paso más cargado.';

  @override
  String get studyPaceSetterAutomatic => 'Automático — el paso más cargado';

  @override
  String studyPaceSetterLost(String target) {
    return '$target — ya no está en este flujo';
  }

  @override
  String get studyPaceSetterDeleted => 'Centro de trabajo o pool eliminado';

  @override
  String get simBlocked => 'Bloqueado';

  @override
  String get simBlockedHelp =>
      'Tiempo que el centro de trabajo pasó sujetando una orden terminada porque el carril siguiente estaba lleno. No cuenta como ocupado: un centro de trabajo atascado está ocupado y no produce nada.';

  @override
  String get simEmptySlotLaneFull => 'Carril lleno';

  @override
  String get stepOperators => 'Operarios';

  @override
  String get stepEquivalentTime => 'Takt time específico del proceso';

  @override
  String get stepEquivalentFollowsTakt => 'Sigue el takt';

  @override
  String get stepEquivalentHelp =>
      'El takt propio de este paso, usado por el equivalente del flujo en lugar del de la línea. Donde centros de trabajo contiguos del mismo tipo reparten su trabajo, este también se llena hasta él, en el mapa, en el Resumen y en una corrida, salvo que sea el último de ellos, que se queda con el resto. Déjalo vacío para seguir el takt de la línea. Rellénalo cuando un takt completo desequilibraría la comparación — una inspección que vale solo una fracción. Los días son días productivos de este centro de trabajo, así que 1 día equivale a un día de takt.';

  @override
  String get stepProblemUnbound =>
      'No se ha seleccionado centro de trabajo ni pool.';

  @override
  String get stepProblemArchived =>
      'Su centro de trabajo ha sido archivado o eliminado.';

  @override
  String get stepProblemNoSchedule =>
      'Ningún periodo de programación cubre este mes.';

  @override
  String get stepProblemEmptyPool => 'Este pool no tiene miembros.';

  @override
  String stepPoolMembers(String count) {
    return 'Pool · $count centros de trabajo';
  }

  @override
  String get inventoryModeQuantity => 'Piezas';

  @override
  String get inventoryModeDuration => 'Espera Fija';

  @override
  String get inventoryPieces => 'Piezas en espera';

  @override
  String get inventoryPiecesHelp =>
      'Contadas como días de stock: piezas ÷ el tamaño de lote promedio de los pedidos de este estudio × takt del periodo mostrado. Un takt cubre un pedido completo.';

  @override
  String get inventoryWait => 'Espera';

  @override
  String get inventoryWaitHelp =>
      'Aquí un día son 24 horas. Si esas horas pasan en el reloj o solo mientras la planta opera lo decide el interruptor de abajo.';

  @override
  String get footerProcessTime => 'Tiempo de proceso';

  @override
  String get footerLeadTime => 'Lead time (días hábiles)';

  @override
  String get footerLeadTimeRunning => 'Lead time (días corridos)';

  @override
  String get footerLeadTimeRunningHelp =>
      'El lead time en días hábiles × 7 ÷ los días que el patrón de turnos trabaja por semana: 1,4 de lunes a viernes, 1 si trabaja todos los días. Es una cifra de planificación, no una medición: una simulación recorre el calendario real de cada centro de trabajo, así que ambas pueden diferir y la corrida es lo que ocurrió.';

  @override
  String get footerPce => 'Eficiencia de proceso';

  @override
  String exportGenerated(String build, String timestamp) {
    return 'FlowMap $build · generado $timestamp';
  }

  @override
  String exportSaved(String path) {
    return 'Guardado en $path';
  }

  @override
  String get simFilterStudies => 'Estudios';

  @override
  String get simFilterCells => 'Células';

  @override
  String get simFilterLines => 'Líneas';

  @override
  String get simFilterPeriod => 'Periodo';

  @override
  String get simFilterPeriodHelp =>
      'Selecciona los pedidos por su fecha de necesidad — la única de las fechas de un pedido que nunca está vacía, así que un pedido que la corrida nunca completó sigue apareciendo en su periodo. La utilización y el tiempo bloqueado de los centros de trabajo siguen describiendo la corrida completa, porque la corrida no guarda lo que haría falta para acotarlos.';

  @override
  String get simFilterPeriodStart => 'Primer mes';

  @override
  String get simFilterPeriodEnd => 'Último mes';

  @override
  String get simFilterAll => 'todos';

  @override
  String get simFilterProjects => 'Proyectos';

  @override
  String get simFilterParts => 'Números de pieza';

  @override
  String get simFilterOrders => 'Órdenes';

  @override
  String get simFilterOrdersHint => 'p. ej. 5, 12';

  @override
  String get simFilterNoProject => '(sin proyecto)';

  @override
  String simFilterOrdersEachStudy(int count) {
    return 'Los números de orden se repiten en cada estudio — hay $count estudios a la vista';
  }

  @override
  String get simFilterClear => 'Quitar Filtros';

  @override
  String get simWorkcentersWholeRun =>
      'Utilización y Bloqueado describen la corrida completa — la corrida no guarda lo que haría falta para acotar el tiempo abierto. Las demás columnas siguen el filtro.';

  @override
  String get simulationRun => 'Simular';

  @override
  String get simulationRunning => 'Ejecutando…';

  @override
  String get dispatchFifo => 'FIFO — por llegada';

  @override
  String get dispatchLifo => 'LIFO';

  @override
  String get dispatchEarliestDueDate => 'Fecha de necesidad más próxima';

  @override
  String get dispatchShortestProcessing => 'Menor tiempo de proceso';

  @override
  String get simulationNoStudies =>
      'Ningún estudio está seleccionado para simular';

  @override
  String get simulationNoStudiesHelp =>
      'Marca un estudio en la barra lateral. Varios estudios de una misma línea son escenarios de una sola realidad, así que una ejecución toma como máximo uno de cada.';

  @override
  String get simProblemNoTakt =>
      'Ningún periodo de takt cubre el día en que empezaría este estudio.';

  @override
  String get simProblemNoOrders =>
      'La secuencia de demanda está vacía: no hay nada que lanzar.';

  @override
  String get simProblemUnboundStep =>
      'Un paso no apunta a ningún centro de trabajo, o su grupo está vacío.';

  @override
  String get simProblemNoPaceSetter =>
      'Ningún paso puede marcar el ritmo de los lanzamientos: todos están sin asignar.';

  @override
  String get simWarningPaceSetterLost =>
      'El marcapasos elegido ya no está en este flujo, así que el ritmo del estudio se marca automáticamente.';

  @override
  String get simulationNeverRun => 'Aún no hay ninguna ejecución';

  @override
  String get simulationNeverRunHelp =>
      'Simular ejecuta todos los estudios seleccionados contra un único modelo de la planta, de modo que las órdenes de una línea retrasan realmente las de otra.';

  @override
  String simulationAbortHorizon(String count) {
    return 'La demanda supera la capacidad. $count órdenes nunca se completaron y la ejecución se abandonó en lugar de seguir indefinidamente.';
  }

  @override
  String get simulationAbortNothingToRun =>
      'No se pudo empezar nada: el calendario de todos los centros de trabajo está cerrado, o ningún estudio tenía una primera orden costeable.';

  @override
  String simulationUndelivered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count órdenes nunca se entregaron',
      one: '1 orden nunca se entregó',
    );
    return '$_temp0 y a la ejecución no le quedaba nada por hacer. Comprueba si el calendario de takt terminó antes de que se abrieran todas las órdenes, si un centro de trabajo aún necesario no vuelve a abrir y si los carriles llenos dejaron centros de trabajo bloqueándose entre sí.';
  }

  @override
  String get simOnTimeDelivery => 'Entregas a tiempo';

  @override
  String simOnTimeOfOrders(String onTime, String orders) {
    return '$onTime de $orders órdenes a tiempo';
  }

  @override
  String get simOnTimeHelp =>
      'Una orden está a tiempo cuando termina en su fecha de necesidad o antes, a cualquier hora de ese día. Se cuenta sobre todas las órdenes, no solo las entregadas: una orden que nunca salió no está a tiempo, diga lo que diga su fecha de necesidad.';

  @override
  String get simDelivered => 'Entregadas';

  @override
  String simDeliveredOf(String delivered, String orders) {
    return '$delivered de $orders';
  }

  @override
  String get simAverageFloat => 'Holgura media';

  @override
  String get simAverageFloatHelp =>
      'Del fin de la orden al final de su fecha de necesidad, promediado sobre las órdenes que terminaron. Positivo es adelanto, con ese margen a favor; negativo es ese retraso. Una orden que nunca terminó no tiene holgura y queda fuera de aquí; arriba sigue contando como tarde.';

  @override
  String get simAverageLeadTime => 'Lead time medio';

  @override
  String get simAverageLeadTimeHelp =>
      'Tiempo de reloj dentro del flujo, desde el lanzamiento hasta el último paso.';

  @override
  String get simTheoreticalLeadTime => 'Lead time teórico';

  @override
  String get simTheoreticalLeadTimeHelp =>
      'Lo que tardarían estas órdenes atravesando la planta tal como está — el trabajo, un cambio de referencia completo en cada paso que visitan y el stock parado en cada cola — recorrido desde el lanzamiento de cada orden por los calendarios reales.';

  @override
  String get simLeadTimeEfficiency => 'Eficiencia del lead time';

  @override
  String get simLeadTimeEfficiencyHelp =>
      'Teórico ÷ real. Por encima del 100% el flujo esperó menos de lo que el estándar prevé; por debajo del 100% esperó más. Las órdenes de arranque — lanzadas antes de la primera entrega de su línea, cuando el flujo aún estaba vacío — quedan fuera.';

  @override
  String get simEmptySlots => 'Ranuras de lanzamiento vacías';

  @override
  String get compareStudiesDifference => 'Diferencias entre estudios';

  @override
  String get compareOccupation => 'Ocupación';

  @override
  String get compareLine => 'Celda y línea';

  @override
  String get compareSameStudy => 'Elige dos estudios distintos.';

  @override
  String get compareNeedsTwo =>
      'Comparar necesita dos estudios de la misma celda y línea';

  @override
  String get compareNeedsTwoHelp =>
      'Duplica un estudio, cambia la copia, incluye la copia en la simulación en lugar del original y simula. Cada estudio se compara en su corrida más reciente.';

  @override
  String compareDifferentBuilds(String before, String after) {
    return 'Estas corridas se hicieron con versiones distintas de FlowMap ($before y $after). Un cambio en la aplicación puede mover los números tanto como un cambio en la planta.';
  }

  @override
  String get compareUnstamped => 'no registrada';

  @override
  String get compareNoInputs =>
      'Ninguna entrada registrada en las dos corridas difiere. Los cambios en un flujo, su demanda o su capacidad no se guardan como entradas de la corrida; si los dos estudios difieren en alguno, esa es la diferencia.';

  @override
  String get compareResults => 'Resultados';

  @override
  String get compareChange => 'Cambio';

  @override
  String get compareInput => 'Entrada';

  @override
  String get compareDispatch => 'Despacho';

  @override
  String comparePoints(String delta) {
    return '$delta pts';
  }

  @override
  String get simReport => 'Informe de simulación';

  @override
  String get simReportExport => 'Informe PDF';

  @override
  String get simReportInputs => 'Entradas';

  @override
  String get simReportLateOrders => 'Órdenes atrasadas';

  @override
  String get simReportNoneLate =>
      'Todas las órdenes de esta vista llegaron a tiempo.';

  @override
  String get simReportNotDelivered => 'No entregada';

  @override
  String get simEmptySlotsHelp =>
      'Ranuras que llegaron sin nada que poner en ellas: la cabeza de la secuencia aún no tenía material, o el flujo ya estaba en su límite de WIP. La secuencia es lo que se estudia, así que una ranura vacía se cuenta en lugar de repararse en silencio.';

  @override
  String get simByQueue => 'Ordenado por tiempo en cola';

  @override
  String get simByShare => 'Ordenado por peso en el flujo';

  @override
  String get simRankingsHelp =>
      'Ambas clasificaciones están aquí porque su desacuerdo es el diagnóstico: una cola larga en un centro de trabajo poco ocupado es un problema de secuenciación, no de capacidad.';

  @override
  String get simQueue => 'Cola';

  @override
  String get simQueueAverage => 'Cola media';

  @override
  String get simVisits => 'Visitas';

  @override
  String get simChangeovers => 'Cambios de referencia';

  @override
  String get utilization => 'Utilización';

  @override
  String get simUtilizationHelp =>
      'Tiempo ocupado ÷ tiempo abierto observado en esta ejecución. No es lo mismo que la ocupación, que es requerido ÷ disponible antes de simular: donde ambas discrepan, la secuenciación o la falta de alimentación se interpusieron.';

  @override
  String get simContributed => 'Cola + proceso + bloqueo';

  @override
  String get simShareOfFlow => 'Peso en el flujo';

  @override
  String get simPerPart => 'Por número de pieza';

  @override
  String get simOrders => 'Órdenes';

  @override
  String get simOnTime => 'A tiempo';

  @override
  String get simNothingRanked => 'Ningún centro de trabajo ejecutó nada.';

  @override
  String simRunSpan(String start, String end) {
    return '$start → $end';
  }

  @override
  String get simEarlierRuns => 'Ejecuciones anteriores';

  @override
  String simRunLabel(String timestamp, String rule) {
    return '$timestamp · $rule';
  }

  @override
  String get simulationRunFailed => 'No se pudo completar la simulación';

  @override
  String get simProductionPlanHelp =>
      'Las filas van en orden de secuencia, que es también el orden de liberación: el motor libera siempre desde la cabeza de la secuencia y nunca la reordena. Las columnas vacías son de una simulación anterior a que FlowMap las registrara.';

  @override
  String get simPlanOrder => 'Orden';

  @override
  String get simPlanOrderStart => 'Inicio';

  @override
  String get simPlanOrderEnd => 'Fin';

  @override
  String get simPlanTakt => 'Takt';

  @override
  String get simPlanTheoreticalLeadTime => 'LT teórico';

  @override
  String get simPlanActualLeadTime => 'LT real';

  @override
  String get simPlanLeadTimeEfficiency => 'Eficiencia';

  @override
  String get simRunQueuesMixed => 'mixto';

  @override
  String get simRunRulesMixed => 'Reglas mixtas.';

  @override
  String simRunQueueRow(String name, String rule) {
    return '$name: $rule';
  }

  @override
  String get simRunDeleteBody =>
      'Se borra la ejecución y todo lo que registró. Los estudios con los que se hizo no se tocan.';

  @override
  String get simGanttView => 'Gantt';

  @override
  String get simGanttEmpty =>
      'Esta ejecución no registró ningún paso, así que no hay nada que dibujar.';

  @override
  String get simGanttGapHelp =>
      'Una barra es el centro de trabajo comprometido con esa orden, incluidas las horas cerradas. Un hueco es un centro de trabajo que no está procesando: cerrado o sin material. Cuánto de ese hueco estaba siquiera abierto se responde en la tabla de colas.';

  @override
  String simGanttOrder(String number) {
    return 'Orden $number';
  }

  @override
  String get simGanttProject => 'Proyecto';

  @override
  String get simGanttCommitted => 'Comprometida';

  @override
  String get simGanttTakt => 'Takt';

  @override
  String get simGanttProcess => 'Tiempo de proceso';

  @override
  String get simGanttWaited => 'Espera antes de empezar';

  @override
  String get simGanttChangeover =>
      'Se pagó un cambio de referencia para empezarla';

  @override
  String simScheduleTail(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count pedidos terminaron después del $date usando el último calendario definido',
      one:
          '1 pedido terminó después del $date usando el último calendario definido',
    );
    return '$_temp0';
  }

  @override
  String get simScheduleTailHelp =>
      'El calendario de takt o el de algún centro de trabajo termina en esa fecha. Un centro de trabajo que supera el final de su calendario sigue con su último periodo; una línea que supera su último periodo de takt no lanza más pedidos. No es un error —una simulación corre hasta que termina el último pedido— pero las cifras posteriores a esa fecha pueden describir una capacidad que nadie ha definido. Amplíe los periodos y vuelva a simular para confirmarlas.';

  @override
  String get settingsDisplay => 'Presentación';

  @override
  String get settingsDateFormatHelp =>
      'Cómo se escriben y se leen las fechas en toda la aplicación, incluida la exportación a Excel. Independiente del idioma de la interfaz. Las fechas ISO siempre se aceptan al escribir, sea cual sea el formato elegido.';

  @override
  String get dateFormatLocale => 'Seguir el idioma del sistema';

  @override
  String get dateFormatDayMonthYear => 'Día/mes/año';

  @override
  String get dateFormatMonthDayYear => 'Mes/día/año';

  @override
  String get dateFormatIso => 'Año-mes-día (ISO)';

  @override
  String simGanttLaneHolds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'El carril admite $count pedidos',
      one: 'El carril admite 1 pedido',
    );
    return '$_temp0';
  }

  @override
  String get simGanttLaneUncapped => 'El carril no tiene límite';

  @override
  String get simGanttStillWaiting => 'Seguía aquí al terminar la simulación';

  @override
  String get simGanttRowsWorkcenters => 'Centros de trabajo';

  @override
  String get simGanttRowsWithLanes => 'Centros de trabajo + carriles';

  @override
  String get simGanttRowsHelp =>
      'Si se dibujan las bandas de cola entre centros de trabajo. Sin ellas el gráfico se lee como un flujo; con ellas, como una cola.';

  @override
  String get simGanttZoomIn => 'Acercar';

  @override
  String get simGanttZoomOut => 'Alejar';

  @override
  String simGanttFloored(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count barras dibujadas más anchas de lo que son',
      one: '1 barra dibujada más ancha de lo que es',
    );
    return '$_temp0';
  }

  @override
  String get simGanttFlooredHelp =>
      'A este zoom estos pasos son más finos que un píxel, así que se dibujan al ancho mínimo para que se vean. Su posición es exacta; su ancho no. Al acercar, el aviso desaparece.';

  @override
  String get exportExcel => 'Exportar a Excel';

  @override
  String get simExportRunSheet => 'Ejecución';

  @override
  String get flowQueueEdit => 'Definir la cola delante de este paso';

  @override
  String flowQueueShared(String target) {
    return 'Una cola por centro de trabajo: todos los pasos que alimentan $target esperan en esta, en este estudio y en los demás.';
  }

  @override
  String get flowQueueName => 'Nombre';

  @override
  String get flowQueueType => 'Tipo de cola';

  @override
  String get flowQueueTypeHelp =>
      'Cómo elige el centro de trabajo siguiente la próxima orden de esta cola. Una cola sin tipo es una fila a la que nadie ha dado una regla; las cuatro reglas son disciplinas, y el mapa dibuja cada una distinta. El rótulo de la cola en el mapa es este tipo y el centro de trabajo ante el que está.';

  @override
  String get flowQueueStock => 'Lo que hay ahora';

  @override
  String get queueTypeQueue => 'Cola — una fila, sin regla';

  @override
  String get queueShortFifo => 'FIFO';

  @override
  String get queueShortLifo => 'LIFO';

  @override
  String get queueShortEarliestDueDate => 'EDD';

  @override
  String get queueShortShortestProcessing => 'SPT';

  @override
  String get queueShortQueue => 'Cola';

  @override
  String get queueTypeSupermarket => 'Supermercado — todavía no';

  @override
  String get flowBatchHelp =>
      'Cuántas piezas cuesta cada caja. Los tiempos de proceso son por pieza, así que una orden de diez ocupa el centro de trabajo diez veces más — que es lo que cobra la simulación. Déjalo vacío para seguir las órdenes que esta pieza tiene.';

  @override
  String get validationNumber => 'Introduce un número';

  @override
  String get validationAboveZero => 'Introduce un número mayor que cero';

  @override
  String get simEmptySlotAwaitingMaterial => 'Esperando material';

  @override
  String get simEmptySlotWipCap => 'Límite de WIP alcanzado';

  @override
  String get flowEndStockInbound => 'Stock de materia prima';

  @override
  String get flowEndStockOutbound => 'Stock de producto terminado';

  @override
  String get flowEndStockQuantity => 'Piezas presentes aquí';

  @override
  String get flowEndStockHelp =>
      'Una observación de lo que hay hoy en planta, en piezas, mostrada como días según el takt del período en pantalla. Cuenta para el lead time y para los días de stock, y nada se despacha desde aquí: los pedidos se liberan por takt, no se retiran de una estantería. Déjalo en blanco si nadie lo ha contado.';

  @override
  String get flowEndStockNone => 'Sin contar';

  @override
  String get stepBalancedMark => '⇄';

  @override
  String stepBalancedHelp(String type, String measured) {
    return 'Reequilibrado entre los centros de trabajo de $type contiguos en este flujo: cada uno se llena hasta su takt y el último se queda con el resto, así que cambiar el takt mueve el reparto sin ninguna otra edición. Aquí se midió $measured, y la tabla de demanda lo sigue guardando.';
  }

  @override
  String get stepRebalance =>
      'Reequilibrar con centros de trabajo contiguos del mismo tipo';

  @override
  String get stepRebalanceHelp =>
      'Los centros de trabajo del mismo tipo que están uno al lado del otro reparten su trabajo: cada uno se llena hasta su takt y el último se queda con el resto, así que cambiar el takt mueve el reparto sin ninguna otra edición. Desactívalo para fijar este centro de trabajo en lo que se midió en él.';

  @override
  String stepRebalanceNoType(String name) {
    return '$name no tiene tipo de centro de trabajo, así que nada dice que sea igual a sus vecinas.';
  }

  @override
  String stepRebalanceNoNeighbour(String type) {
    return 'Ningún paso contiguo comparte el tipo $type.';
  }

  @override
  String get stepRebalanceNoWork =>
      'Esta pieza no tiene tiempo aquí, así que el centro de trabajo no reparte trabajo.';

  @override
  String stepRebalanceOn(String type) {
    return 'Repartiendo trabajo con los centros de trabajo $type contiguos.';
  }

  @override
  String simRunTakt(String takt) {
    return 'Ejecutado con $takt';
  }

  @override
  String simRunTaktChanges(String date) {
    return 'El takt cambió el $date, dentro de esta simulación.';
  }

  @override
  String get simRunTaktMixed => 'mixto';

  @override
  String flowTaktChanges(String from, String to, String date, String shown) {
    return 'Takt $from → $to el $date — mostrando $shown';
  }

  @override
  String simRunCadenceEnded(String study, String date, int count) {
    return '$study dejó de abrir pedidos el $date: su calendario de takt termina ahí y $count no se abrieron.';
  }

  @override
  String get settingsLanguageHelp =>
      'En qué idioma se muestra la aplicación. Seguir el sistema usa el idioma de Windows.';

  @override
  String get settingsTheme => 'Apariencia';

  @override
  String get settingsThemeHelp =>
      'Si la aplicación se muestra en claro u oscuro. Seguir el sistema usa el modo de color de Windows.';

  @override
  String get settingsThemeSystem => 'Seguir el sistema';

  @override
  String get settingsThemeLight => 'Claro';

  @override
  String get settingsThemeDark => 'Oscuro';

  @override
  String get languageEn => 'English';

  @override
  String get languageEs => 'Español';

  @override
  String get languagePt => 'Português';

  @override
  String stepRebalanceOnWithRework(
    String type,
    String filled,
    String capacity,
    String rework,
  ) {
    return 'Comparte trabajo con los centros de trabajo $type contiguos. Llenado hasta $filled de $capacity: con un $rework% de retrabajo, ese contenido ocupa un takt completo.';
  }

  @override
  String stepRebalanceRemainder(String type, String filled, String capacity) {
    return 'Comparte trabajo con los centros de trabajo $type contiguos. Ellos se llenan hasta su takt y este se queda con lo que sobra: $filled, dentro de las $capacity que cabe en un takt.';
  }

  @override
  String stepRebalanceRemainderOver(
    String type,
    String filled,
    String capacity,
  ) {
    return 'Comparte trabajo con los centros de trabajo $type contiguos. Ellos se llenan hasta su takt y este se queda con lo que sobra: $filled, por encima de las $capacity que cabe en un takt. El grupo necesita más de lo que tienen sus centros de trabajo.';
  }

  @override
  String get occupationView => 'Ocupación';

  @override
  String get occupationType => 'Tipo';

  @override
  String get occupationLine => 'Línea';

  @override
  String get occupationUngraphable =>
      'Esta simulación se hizo antes de que la app registrara cuánto valía un mes de un centro de trabajo, así que no se puede graficar. Vuelve a simular para obtener el gráfico.';

  @override
  String get projectSettingsFloat => 'Umbrales de holgura';

  @override
  String get projectSettingsFloatHelp =>
      'Dónde la matriz de holgura se pone roja y verde. Entre las dos, ámbar.';

  @override
  String get projectFloatRed => 'Rojo en o por debajo de (días)';

  @override
  String get projectFloatGreen => 'Verde en o por encima de (días)';

  @override
  String get projectFloatRedHelp =>
      'Un pedido con esta holgura o menos se dibuja en rojo. 0 es un pedido entregado en su fecha, a tiempo y sin ninguna; por debajo de 0 es tarde.';

  @override
  String get projectFloatGreenHelp =>
      'Un pedido con al menos esta holgura se dibuja en verde.';

  @override
  String get floatMatrixTitle => 'Holgura de entrega';

  @override
  String get floatMatrixHelp =>
      'Las columnas son el mes de la fecha de necesidad del pedido; las filas, su orden dentro de ese mes por fecha. Las celdas son holgura en días: 0 es entregado en la fecha, positivo es adelantado y negativo es tarde.';

  @override
  String get floatMatrixUndelivered => 'Nunca entregado';

  @override
  String get floatMatrixEmpty =>
      'Ningún pedido de este corte tiene fecha de necesidad que situar.';

  @override
  String floatLegendRed(String days) {
    return '$days d o menos';
  }

  @override
  String floatLegendAmber(String red, String green) {
    return 'Entre $red d y $green d';
  }

  @override
  String floatLegendGreen(String days) {
    return '$days d o más';
  }

  @override
  String get simTabOverview => 'Resumen';

  @override
  String get simTabPlan => 'Plan de producción';

  @override
  String get simPlanByStudy => 'Por Estudio';

  @override
  String get simPlanCombined => 'Combinado';

  @override
  String get simPlanStudy => 'Estudio';

  @override
  String get simPlanCell => 'Célula';

  @override
  String get simPlanLine => 'Línea';

  @override
  String get simRunCovers => 'Estudios en esta simulación';

  @override
  String get simRunCoversFiltered => 'excluido por el filtro';

  @override
  String simRunMade(String date) {
    return 'Ejecución del $date.';
  }

  @override
  String simRunOrdersSpan(String start, String end) {
    return 'Órdenes del $start al $end.';
  }

  @override
  String get simFilter => 'Filtrar';

  @override
  String get simFilterNothing => 'Todos los estudios, todas las piezas';

  @override
  String get simFilterReset => 'Quitar';

  @override
  String get simFilterNoOrders => 'Ninguna orden cumple este filtro.';

  @override
  String get simOnTimeOfAll => 'de las órdenes entregadas a tiempo';

  @override
  String simOrdersLate(int late, String orders) {
    String _temp0 = intl.Intl.pluralLogic(
      late,
      locale: localeName,
      other: '$late de $orders órdenes llegaron tarde',
      one: '1 de $orders órdenes llegó tarde',
      zero: 'Ninguna orden llegó tarde',
    );
    return '$_temp0';
  }

  @override
  String simSquares(String orders, String onTime, String late) {
    return '$orders órdenes: $onTime a tiempo, $late tarde';
  }

  @override
  String simSquaresOnTime(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A tiempo, $count órdenes',
      one: 'A tiempo, 1 orden',
    );
    return '$_temp0';
  }

  @override
  String simSquaresLate(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tarde, $count órdenes',
      one: 'Tarde, 1 orden',
    );
    return '$_temp0';
  }

  @override
  String simSquaresScale(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Un cuadrado son $count órdenes.',
      one: 'Un cuadrado es una orden.',
    );
    return '$_temp0';
  }

  @override
  String simBottleneckIs(String name, String occupation) {
    return 'El cuello de botella es $name, al $occupation.';
  }

  @override
  String simOpenInGantt(String name) {
    return 'Abrir $name en el Gantt';
  }

  @override
  String get simSeeOccupation => 'Ver la ocupación por mes';

  @override
  String get simulationRunFinished => 'La simulación ha terminado.';

  @override
  String simulationStudiesNotReady(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count estudios no están listos para simular',
      one: '1 estudio no está listo para simular',
    );
    return '$_temp0';
  }

  @override
  String get occupationByWorkcenter => 'Por Centro de Trabajo';

  @override
  String get occupationByLine => 'Por Línea';

  @override
  String get occupationByType => 'Por Tipo';

  @override
  String get occupationWorkcenterType => 'Tipo de centro de trabajo';

  @override
  String get occupationUntyped => 'Sin tipo';

  @override
  String get occupationUnitPercent => '%';

  @override
  String get occupationUnitHours => 'Horas';

  @override
  String get occupationUnitGap => 'Diferencia';

  @override
  String get occupationWorkcenter => 'Centro de trabajo';

  @override
  String get occupationAmberAbove => 'Ámbar por encima de';

  @override
  String get occupationRedAbove => 'Rojo por encima de';

  @override
  String get occupationBands =>
      'Dónde la cuadrícula de ocupación pasa a ámbar y a rojo. Un centro de trabajo al que se le piden más horas de las que tiene abiertas está excedido por definición; la banda ámbar es el margen que queda para el cambio que trae el siguiente pedido.';

  @override
  String get occupationProcess => 'Proceso';

  @override
  String get occupationRework => 'Retrabajo';

  @override
  String get occupationChangeover => 'Cambio';

  @override
  String get occupationOutsideFilter => 'Fuera del filtro';

  @override
  String occupationWorkcentersAggregated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count centros de trabajo agregados',
      one: '1 centro de trabajo agregado',
    );
    return '$_temp0';
  }

  @override
  String get occupationTipDemand => 'Demanda';

  @override
  String get occupationTipCapacity => 'Capacidad';

  @override
  String occupationHours(Object hours) {
    return '$hours h';
  }

  @override
  String get occupationTotal => 'TOTAL';

  @override
  String get occupationAllMonths => 'todos los meses mostrados';

  @override
  String get floatAverage => 'PROM';

  @override
  String floatAverageHelp(Object days) {
    return '$days días de holgura en promedio.';
  }

  @override
  String get demandPasteHint =>
      'Escriba un valor, o pegue un bloque de Excel con Ctrl+V.';

  @override
  String get occupationBandsTitle => 'Bandas de ocupación';

  @override
  String get documentsTitle => 'Proyectos';

  @override
  String get documentsNone => 'Ningún proyecto abierto.';

  @override
  String get documentsOpen => 'Abrir…';

  @override
  String get documentsNew => 'Nuevo proyecto…';

  @override
  String get documentsRecent => 'Recientes';

  @override
  String documentsIsOpen(String name) {
    return '$name está abierto';
  }

  @override
  String get documentsGoToProject => 'Ir al proyecto';

  @override
  String get documentsOpenNow => 'Abierto ahora';

  @override
  String get documentsTakenHere =>
      'Este proyecto ya está abierto en FlowMap en este equipo. Si FlowMap se cerró de forma inesperada, el proyecto se libera solo en cinco minutos.';

  @override
  String get documentsMissing => 'No encontrado ahora mismo';

  @override
  String get documentsMissingHelp =>
      'El archivo puede estar en una unidad no conectada. No se ha olvidado.';

  @override
  String get documentsForget => 'Quitar de esta lista';

  @override
  String get documentsClose => 'Cerrar proyecto';

  @override
  String documentsSaved(String time) {
    return 'Guardado $time';
  }

  @override
  String get documentsSaving => 'Guardando…';

  @override
  String get documentsSaveFailed => 'No se pudo guardar';

  @override
  String get documentsSaveFailedHelp =>
      'Tus últimos cambios no están en el archivo, y podrías perderlos si cierras el proyecto ahora. Comprueba que la unidad esté conectada y que la carpeta tenga espacio y te permita añadir archivos.';

  @override
  String get documentsSaveConflict => 'Archivo cambiado fuera';

  @override
  String get documentsSaveConflictHelp =>
      'El archivo de este proyecto se reemplazó mientras estaba abierto, así que FlowMap no lo sobrescribe. Tu trabajo está a salvo: al cerrar el proyecto se guarda como una copia aparte junto al archivo.';

  @override
  String documentsConflictKept(String name) {
    return 'El archivo se reemplazó mientras el proyecto estaba abierto, así que tu trabajo se guardó aparte como $name.';
  }

  @override
  String documentsTaken(String who) {
    return '$who tiene este proyecto abierto';
  }

  @override
  String get documentsTakenHelp =>
      'Solo una persona puede editar un proyecto a la vez. Inténtalo de nuevo en unos minutos o pídele que lo cierre.';

  @override
  String get documentsConverted =>
      'Tu trabajo existente ahora es un archivo de proyecto.';

  @override
  String get documentsOpenFailed => 'No se pudo abrir este archivo';

  @override
  String documentsOriginalKept(String name) {
    return 'Faltaba algo en el archivo de este proyecto, así que ahora aparece como “?” o se quitó lo que dependía de ello. El archivo como estaba se conserva como $name.';
  }

  @override
  String get documentsOriginalNotKept =>
      'Tus cambios no se están guardando. Falta algo en el archivo de este proyecto, y FlowMap no pudo conservar una copia de cómo estaba. Comprueba que su carpeta tenga espacio y te permita añadir archivos.';

  @override
  String documentsOpening(String name) {
    return 'Abriendo $name…';
  }

  @override
  String get workingOnFile => 'Trabajando en el archivo…';

  @override
  String get documentsCurrentUnsaved =>
      'No se pudo guardar el proyecto abierto, así que sigue abierto y no se abrió nada más. Comprueba que su carpeta esté accesible e inténtalo de nuevo.';

  @override
  String documentsClosedToo(String name) {
    return 'También hubo que cerrar $name. Tu trabajo en él está guardado: ábrelo de nuevo para continuar.';
  }

  @override
  String documentsClosedTooCopy(String name, String copy) {
    return 'También hubo que cerrar $name. Su archivo se reemplazó mientras estaba abierto, así que tu trabajo se guardó aparte como $copy: abre ese archivo para continuar.';
  }

  @override
  String get resourcesNeedDocument => 'Abre un proyecto para ver su planta';

  @override
  String get resourcesNeedDocumentHelp =>
      'Los centros de trabajo, células, líneas y patrones de turno pertenecen a un proyecto y viajan dentro de su archivo.';

  @override
  String get resourcesNoWorkcenters => 'Añade tu primer centro de trabajo';

  @override
  String get resourcesNoWorkcentersHelp =>
      'Un proyecto nuevo empieza vacío. Empieza por una célula de producción y luego sus líneas y centros de trabajo — o abre un proyecto existente y guarda una copia.';

  @override
  String get documentsSaveAs => 'Guardar una copia…';

  @override
  String get templatesEmpty => 'Aún no hay plantillas';

  @override
  String get templatesEmptyHelp =>
      'Guarda un estudio como plantilla y aparecerá aquí. Una plantilla es el flujo de un estudio, que puedes aplicar a cualquier proyecto: sus centros de trabajo se emparejan por nombre y lo que falte se crea.';

  @override
  String get templatesSaveStudy => 'Guardar como plantilla…';

  @override
  String get templatesIncludeDemand => 'Incluir piezas y secuencia de demanda';

  @override
  String get templatesSaved => 'Guardado como plantilla';

  @override
  String get templatesSaveFailed => 'No se pudo guardar la plantilla';

  @override
  String get templatesApply => 'Aplicar a este proyecto';

  @override
  String get templatesNeedDocument =>
      'Abre un proyecto para aplicar una plantilla';

  @override
  String templatesApplied(String study) {
    return 'Aplicado como $study';
  }

  @override
  String templatesAppliedDetail(int matched, int created) {
    return '$matched emparejados, $created creados';
  }

  @override
  String get templatesDelete => 'Eliminar plantilla';

  @override
  String get templatesWithDemand => 'con demanda';

  @override
  String get templatesNoDemand => 'solo flujo';

  @override
  String templatesStepCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pasos',
      one: '1 paso',
    );
    return '$_temp0';
  }

  @override
  String get navScaleTooltip => 'Escala de la interfaz';

  @override
  String get navAbout => 'Acerca de';

  @override
  String get settingsAboutHelp =>
      'La versión, la guía de uso y dónde están los archivos';

  @override
  String get aboutBuild => 'Versión';

  @override
  String get aboutCopy => 'Copiar';

  @override
  String get aboutUnstamped =>
      'Esta versión se empaquetó sin etiqueta, por lo que sus exportaciones no pueden rastrearse hasta una publicación.';

  @override
  String get aboutYourWork => 'Tus proyectos';

  @override
  String get aboutYourWorkHelp =>
      'Donde se guardan por defecto los proyectos y plantillas nuevos. Puedes guardarlos donde quieras.';

  @override
  String get aboutAppData => 'Archivos propios de FlowMap';

  @override
  String get aboutAppDataHelp =>
      'Ajustes, el registro de diagnóstico y los resultados de simulación. Tus proyectos no están aquí.';

  @override
  String get aboutDiagnostics => 'Diagnóstico';

  @override
  String get aboutOpenFolder => 'Abrir carpeta';

  @override
  String get documentsExample => 'Abrir el ejemplo';

  @override
  String get documentsExampleHelp =>
      'Una planta de muestra, lista para simular. Se abre como tu propia copia, así que nada de lo que cambies toca el original.';

  @override
  String get documentsExampleFile => 'Ejemplo de FlowMap.flowmap';

  @override
  String get aboutUserGuide => 'Guía de uso';

  @override
  String get startupOpening => 'Abriendo tus datos…';

  @override
  String get startupOpeningHelp =>
      'El primer inicio después de una actualización puede tardar un minuto.';

  @override
  String get startupFailed => 'FlowMap no pudo abrir sus datos';

  @override
  String get startupFailedHelp =>
      'No se ha borrado nada. Abre la carpeta de abajo y envía el archivo log.txt a quien te dio FlowMap.';

  @override
  String startupFailedBackup(String file) {
    return 'Una copia de tus datos de antes de esta actualización está en la misma carpeta: $file.';
  }

  @override
  String get startupCopyDetails => 'Copiar detalles';

  @override
  String get startupRetry => 'Reintentar';

  @override
  String get aboutOpenLog => 'Abrir registro';

  @override
  String plantMoveTitle(String project, String plant) {
    return '¿Trasladar $project a $plant?';
  }

  @override
  String plantMoveMatched(String plant, String names) {
    return 'Encontrado en $plant por nombre: $names';
  }

  @override
  String plantMoveCreated(String plant, String from, String names) {
    return 'No está en $plant, así que se copia desde $from: $names';
  }

  @override
  String plantMoveNothingCreated(String plant) {
    return '$plant ya tiene todos los nombres que usa este proyecto, así que no se copia nada.';
  }

  @override
  String plantMoveStudies(String count, String from) {
    return 'Estudios que se trasladan: $count, con sus horarios, takt, colas y excepciones de calendario. $from queda como está.';
  }

  @override
  String get plantMoveConfirm => 'Trasladar proyecto';

  @override
  String plantMoveDone(String plant) {
    return 'Trasladado a $plant.';
  }

  @override
  String get plantMoveFailed =>
      'No se pudo trasladar el proyecto y no se cambió nada.';

  @override
  String get stepPanelStep => 'Paso';

  @override
  String get stepPanelNew => 'Paso nuevo';

  @override
  String stepPanelPlace(int number, int total) {
    return 'Paso $number de $total';
  }

  @override
  String stepPanelBefore(String step) {
    return 'Antes de $step';
  }

  @override
  String get stepPanelPrevious => 'Paso anterior';

  @override
  String get stepPanelNext => 'Paso siguiente';

  @override
  String get stepPanelMore => 'Más opciones del paso';

  @override
  String get stepPanelClose => 'Cerrar panel';

  @override
  String stepPanelQueue(String step) {
    return 'Cola antes de $step';
  }

  @override
  String stepPanelCalculated(String period) {
    return 'Calculado para $period';
  }

  @override
  String get stepSave => 'Guardar paso';

  @override
  String get stepSaveFailed =>
      'No se pudo guardar el paso y no se cambió nada. Lo que escribiste sigue en el panel.';

  @override
  String stepUnsavedTitle(String step) {
    return '¿Guardar los cambios de $step?';
  }

  @override
  String get stepUnsavedBody => 'Todavía no están guardados.';

  @override
  String get stepUnsavedInvalid =>
      'Todavía no están guardados, y no se podrá hasta corregir los campos marcados en rojo.';

  @override
  String get stepUnsavedDiscard => 'Descartar';

  @override
  String get stepUnsavedKeep => 'Seguir editando';
}
