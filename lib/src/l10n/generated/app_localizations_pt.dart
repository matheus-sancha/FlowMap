// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get appTitle => 'FlowMap';

  @override
  String get navAllProjects => 'Todos os projetos';

  @override
  String get navStudies => 'Estudos';

  @override
  String get navResults => 'Resultados';

  @override
  String navResultsOnTime(String percent) {
    return '$percent no prazo';
  }

  @override
  String get navCompare => 'Comparar';

  @override
  String get sidebarCollapse => 'Recolher a barra lateral';

  @override
  String get sidebarExpand => 'Expandir a barra lateral';

  @override
  String get sidebarWidth => 'Largura da barra lateral';

  @override
  String get navTemplates => 'Modelos de estudo';

  @override
  String get navResources => 'Recursos';

  @override
  String get navSettings => 'Configurações';

  @override
  String get actionEdit => 'Editar';

  @override
  String get actionDelete => 'Excluir';

  @override
  String get actionArchive => 'Arquivar';

  @override
  String get actionRestore => 'Restaurar';

  @override
  String get actionSave => 'Salvar';

  @override
  String get actionCancel => 'Cancelar';

  @override
  String get actionDuplicate => 'Duplicar';

  @override
  String get actionRename => 'Renomear';

  @override
  String get fieldName => 'Nome';

  @override
  String get fieldNotes => 'Observações';

  @override
  String get fieldStart => 'Início';

  @override
  String get fieldEnd => 'Fim';

  @override
  String get validationRequired => 'Obrigatório';

  @override
  String get validationNameTaken => 'Esse nome já está em uso aqui';

  @override
  String get resourcesTitle => 'Recursos';

  @override
  String get resourcesEmpty =>
      'Nenhuma planta ainda. Crie uma para começar a montar estudos.';

  @override
  String get resourcesShowArchived => 'Mostrar arquivados';

  @override
  String get resourcesArchivedBadge => 'Arquivado';

  @override
  String get plant => 'Planta';

  @override
  String get plantNew => 'Nova Planta';

  @override
  String get productionCell => 'Célula de produção';

  @override
  String get productionCells => 'Células de produção';

  @override
  String get productionCellNew => 'Nova Célula de Produção';

  @override
  String get productionLine => 'Linha de produção';

  @override
  String get productionLines => 'Linhas de produção';

  @override
  String get productionLineNew => 'Nova Linha de Produção';

  @override
  String get workcenter => 'Centro de trabalho';

  @override
  String get studyTabCapacity => 'Capacidade';

  @override
  String get exceptionsScope =>
      'Aplica-se ao projeto inteiro — a todos os seus estudos.';

  @override
  String get projectSettings => 'Definições do projeto';

  @override
  String get projectMenu => 'Menu do projeto';

  @override
  String get projectCalendarExceptions => 'Exceções de calendário';

  @override
  String get projectSettingsIdentity => 'Identidade';

  @override
  String get projectPatternHelp =>
      'O padrão de turnos de onde cada centro de trabalho deste projeto lê as suas horas abertas. Alterá-lo redefine o horário de todos os centros de trabalho, e todos os números deles derivados.';

  @override
  String get calendarExceptions => 'Exceções';

  @override
  String get schedulesTaktScope =>
      'compartilhado por todos os estudos desta linha';

  @override
  String get schedulesWorkcentersScope => 'o fluxo deste estudo';

  @override
  String get workcenters => 'Centros de trabalho';

  @override
  String get workcenterNew => 'Novo Centro de Trabalho';

  @override
  String get workcenterType => 'Tipo de centro de trabalho';

  @override
  String get workcenterTypes => 'Tipos de centro de trabalho';

  @override
  String get workcenterTypeNew => 'Novo tipo de centro de trabalho';

  @override
  String get workcenterLines => 'Exibido sob estas linhas';

  @override
  String get workcenterLinesHelp =>
      'Apenas organizacional. Qualquer estudo de qualquer linha pode usar este centro de trabalho, marque o que marcar, e um centro de trabalho que atende duas linhas fica sob as duas.';

  @override
  String get workcenterNoLines =>
      'Esta planta ainda não tem linhas de produção.';

  @override
  String workcenterOnLines(String count) {
    return 'em $count linhas';
  }

  @override
  String workcenterRemoveFromLine(String line) {
    return 'Tirar de $line';
  }

  @override
  String get workcenterDeleteBody =>
      'Isto remove o centro de trabalho da planta, não só desta linha. Os horários vão junto.';

  @override
  String get workcenterTypeIcon => 'Ícone';

  @override
  String get workcenterTypeLabourPaced => 'Os Operadores Ditam o Ritmo';

  @override
  String get workcenterCapacityType =>
      'Tipo de Capacidade do Centro de Trabalho';

  @override
  String get workcenterCapacityMachine => 'Ritmo de Máquina';

  @override
  String get workcenterCapacityOperator => 'Ritmo de Operador';

  @override
  String get workcenterTypeLabourPacedHelp =>
      'Ritmo de Máquina: a máquina anda no próprio ritmo seja quem for que esteja nela e a equipe apenas abre o turno — um segundo operador num CNC não dobra a produção. Ritmo de Operador: uma bancada, uma cabine ou uma mesa de inspeção, onde a equipe do turno é a capacidade. Os tempos de processo são informados como o trabalho de um operador nos dois casos. A preparação e a desmontagem não: duram o tempo informado com quantas pessoas houver no turno, e ocupam a equipe inteira enquanto duram.';

  @override
  String get workcenterTypeNone => 'Sem ícone';

  @override
  String get workcenterTypeEdit => 'Tipo de centro de trabalho';

  @override
  String get iconMachining => 'Usinagem';

  @override
  String get iconLathe => 'Torno';

  @override
  String get iconMilling => 'Fresamento';

  @override
  String get iconDrilling => 'Furação';

  @override
  String get iconGrinding => 'Retífica';

  @override
  String get iconCutting => 'Corte';

  @override
  String get iconBending => 'Dobra';

  @override
  String get iconPress => 'Prensa';

  @override
  String get iconWelding => 'Solda';

  @override
  String get iconCladding => 'Revestimento';

  @override
  String get iconHeatTreatment => 'Tratamento térmico';

  @override
  String get iconCoating => 'Camada';

  @override
  String get iconPainting => 'Pintura';

  @override
  String get iconCleaning => 'Limpeza';

  @override
  String get iconAssembly => 'Montagem';

  @override
  String get iconRobot => 'Robô';

  @override
  String get iconConveyor => 'Transportador';

  @override
  String get iconInspection => 'Inspeção';

  @override
  String get iconTesting => 'Ensaio';

  @override
  String get iconMeasuring => 'Medição';

  @override
  String get iconPacking => 'Embalagem';

  @override
  String get iconStorage => 'Armazém';

  @override
  String get workcenterPool => 'Pool de centros de trabalho';

  @override
  String get workcenterPools => 'Pools de centros de trabalho';

  @override
  String get workcenterPoolNew => 'Novo Pool';

  @override
  String get workcenterPoolMembers => 'Membros';

  @override
  String get workcenterPoolEmpty =>
      'Um pool precisa de pelo menos um centro de trabalho.';

  @override
  String get shiftPattern => 'Padrão de turnos';

  @override
  String get shiftPatterns => 'Padrões de turnos';

  @override
  String get shiftPatternNew => 'Novo padrão de turnos';

  @override
  String get shiftPatternCycle => 'Ciclo';

  @override
  String get shiftPatternCycleFixedWeekly => 'Semanal Fixo';

  @override
  String get shiftPatternCycleRotating => 'Revezamento (Contínuo)';

  @override
  String get shiftPatternWorkingDays => 'Dias úteis base';

  @override
  String get shiftPatternShifts => 'Turnos';

  @override
  String get shiftPatternShiftNew => 'Adicionar Turno';

  @override
  String get shiftPatternNoShifts =>
      'Um padrão precisa de pelo menos um turno.';

  @override
  String get shiftLabel => 'Identificação';

  @override
  String get shiftStart => 'Início';

  @override
  String get shiftEnd => 'Fim';

  @override
  String get weekdayMon => 'Seg';

  @override
  String get weekdayTue => 'Ter';

  @override
  String get weekdayWed => 'Qua';

  @override
  String get weekdayThu => 'Qui';

  @override
  String get weekdayFri => 'Sex';

  @override
  String get weekdaySat => 'Sáb';

  @override
  String get weekdaySun => 'Dom';

  @override
  String confirmDeleteTitle(String name) {
    return 'Excluir $name?';
  }

  @override
  String get confirmDeleteBody => 'Isso não pode ser desfeito.';

  @override
  String get settingsLanguage => 'Idioma';

  @override
  String get settingsLanguageSystem => 'Seguir o sistema';

  @override
  String get settingsDateFormat => 'Formato de data';

  @override
  String get comingSoon => 'Em breve';

  @override
  String get valueNone => 'Nenhum';

  @override
  String get workcenterAddExisting => 'Adicionar Existente';

  @override
  String get workcenterNoneToAdd =>
      'Todos os centros de trabalho desta planta já estão nesta linha.';

  @override
  String get workcenterTypeUnset => 'Sem tipo';

  @override
  String get workcenterTypeDeleteBody =>
      'Os centros de trabalho que usam este tipo continuam funcionando; o tipo deles é limpo.';

  @override
  String get workcenterPoolNoCandidates =>
      'Esta planta ainda não tem centros de trabalho.';

  @override
  String get resourcesUnassigned => 'Fora de linha';

  @override
  String get resourcesUnassignedHelp =>
      'Centros de trabalho que pertencem à planta mas não estão sob uma linha de produção.';

  @override
  String get shiftPatternRotatingHelp =>
      'Opera todos os dias. Os turnos são janelas de tempo, não equipes — quatro equipes revezando em duas janelas de 12 horas são dois turnos aqui, porque a capacidade vem das janelas cobertas.';

  @override
  String get shiftPatternEveryDay => 'Todos os dias';

  @override
  String get shiftPatternNoWorkingDays => 'Sem dias úteis';

  @override
  String shiftPatternOpenPerDay(String duration) {
    return 'Aberto $duration/dia';
  }

  @override
  String get shiftBreakMinutes => 'Intervalo (min)';

  @override
  String shiftBreakOf(String duration) {
    return 'Intervalo $duration';
  }

  @override
  String get projectNew => 'Novo Projeto';

  @override
  String get projectsEmpty => 'Nenhum projeto ainda.';

  @override
  String get projectMissing => 'Esse projeto não existe mais.';

  @override
  String get projectNeedsPlant =>
      'Crie uma planta em Recursos antes de iniciar um projeto.';

  @override
  String get projectPlantHelp =>
      'A planta em que os estudos deste projeto rodam. Escolher outra move o projeto inteiro: centros de trabalho, grupos, células e linhas são encontrados pelo nome, e o que faltar é copiado. A planta que ele deixa não é alterada.';

  @override
  String get projectDeleteBody =>
      'Os estudos, programações e fluxos vão junto. Isso não pode ser desfeito.';

  @override
  String get study => 'Estudo';

  @override
  String get studyNew => 'Novo Estudo';

  @override
  String get studiesEmpty => 'Nenhum estudo neste projeto ainda.';

  @override
  String get studyNameHint => 'Situação atual';

  @override
  String get studyNeedsLine => 'Esta planta ainda não tem linhas de produção.';

  @override
  String get studyLineHelp =>
      'Um estudo pertence a uma linha. Vários estudos da mesma linha são cenários; só um pode ser selecionado para a simulação.';

  @override
  String get studyDeleteBody =>
      'O fluxo e as anotações vão junto. Isso não pode ser desfeito.';

  @override
  String studyActions(String name) {
    return 'Ações de $name';
  }

  @override
  String get studyInRun => 'Incluído na simulação';

  @override
  String get studyTabSettings => 'Definições do estudo';

  @override
  String get studyTabTakt => 'Takt do fluxo';

  @override
  String get studySettingsIdentity => 'Identidade';

  @override
  String get studySettingsInRuns => 'Configurações de simulação';

  @override
  String get studyName => 'Nome';

  @override
  String get studyLine => 'Linha de produção';

  @override
  String get studyIncludeInRuns => 'Incluir na simulação';

  @override
  String get studyIncludeInRunsHelp =>
      'Uma corrida toma todos os estudos incluídos ao mesmo tempo, disputando a mesma fábrica.';

  @override
  String get studyWipCap => 'Limite de WIP';

  @override
  String get studyWipCapUnlimited => 'Sem limite';

  @override
  String get studyWipCapHelp =>
      'O máximo de ordens que este estudo pode ter no fluxo ao mesmo tempo. Uma liberação espera por uma conclusão, que é o que torna o fluxo puxado em vez de empurrado. Em branco é sem limite.';

  @override
  String get studyTabFlow => 'Fluxo';

  @override
  String get studyTabDemand => 'Demanda';

  @override
  String get studyTabSummary => 'Resumo';

  @override
  String get actionMoveUp => 'Subir';

  @override
  String get actionMoveDown => 'Descer';

  @override
  String get validationNotADuration => 'Não é um tempo';

  @override
  String get validationNotADate => 'Não é uma data';

  @override
  String get validationPositiveNumber => 'Um número maior que zero';

  @override
  String get validationUnknownUnit =>
      'Não é uma unidade — tente dias, horas, min ou s';

  @override
  String get validationNotAPercentage => 'Uma percentagem entre 0 e 100';

  @override
  String get validationPositiveWhole => 'Um número inteiro maior que zero';

  @override
  String get validationUnknownPart =>
      'Nenhuma peça com esse número neste estudo';

  @override
  String get stepProblemNoProcessTime =>
      'Esta peça não tem tempo de processo aqui.';

  @override
  String get stepEquivalence => 'Equivalente';

  @override
  String get footerEquivalence => 'Equivalente';

  @override
  String get footerEquivalenceHelp =>
      'O tempo de processo desta peça em todo o fluxo dividido pelo do equivalente de fluxo. 1,13 significa que consome 1,13 takts da capacidade da linha. Só trabalho: as trocas não são contadas.';

  @override
  String get flowSourceNeedsDemand =>
      'Precisa de pelo menos uma peça na aba Demanda';

  @override
  String get mm3 => 'MM3';

  @override
  String get mm3Column => 'MM3';

  @override
  String get mm3Scope => 'Medido sobre';

  @override
  String get mm3WholeFlow => 'Fluxo inteiro';

  @override
  String get mm3Smoothness => 'Desvio médio';

  @override
  String get mm3SmoothnessHelp =>
      'O quanto a média móvel fica longe de 1,0 em média. 1,0 é um takt da capacidade do escopo por pedido, ou seja, uma sequência perfeitamente nivelada.';

  @override
  String get mm3SlotLoad => 'Carga do slot';

  @override
  String get mm3NoSequence => 'Ainda não há pedidos na sequência.';

  @override
  String get mm3NotMeasurable =>
      'Nada a medir ainda: as peças desta sequência não têm tempos de processo neste escopo.';

  @override
  String get mm3Help =>
      'Uma média móvel centrada de três sobre a sequência, vazia nas duas pontas.';

  @override
  String get summaryOccupation => 'Ocupação por centro de trabalho';

  @override
  String get summaryDemandTakt => 'Takt de demanda';

  @override
  String get summaryRequired => 'Necessário';

  @override
  String get summaryAvailable => 'Disponível';

  @override
  String get summaryOperatorsAllocated => 'Operadores alocados';

  @override
  String get summaryOperatorsNeeded => 'Operadores necessários';

  @override
  String get summaryNoSteps =>
      'Este fluxo ainda não tem passos de processo vinculados.';

  @override
  String get summaryNothingToRank =>
      'Nada a classificar ainda: nenhum passo tem horário e demanda ao mesmo tempo.';

  @override
  String get summaryOverloaded =>
      'Acima de 100 %: este centro de trabalho não dá conta, seja qual for a ordem da sequência.';

  @override
  String get summaryWithinCapacity => 'Dentro da capacidade deste período.';

  @override
  String get summaryNoDemandTakt =>
      'Ainda não há takt de demanda: é preciso um centro de trabalho com horas e pedidos com data neste período.';

  @override
  String summaryBottleneck(String name, String occupation) {
    return 'Gargalo: $name a $occupation';
  }

  @override
  String summaryOrdersDue(String count) {
    return '$count pedidos no período';
  }

  @override
  String summaryVisitsHelp(String count) {
    return 'O fluxo passa $count vezes por este centro de trabalho, e cada visita o carrega.';
  }

  @override
  String summaryMissingTimes(String count) {
    return '$count peças do período não têm tempo de processo aqui, então as horas necessárias estão subestimadas.';
  }

  @override
  String summaryRequiredHelp(
    String work,
    String changeovers,
    String changeover,
  ) {
    return '$work de tempo de processo mais $changeovers setups valendo $changeover.';
  }

  @override
  String summaryOccupationHelp(
    String occupation,
    String required,
    String available,
  ) {
    return '$occupation = $required necessárias sobre $available disponíveis.';
  }

  @override
  String get summaryOperatorHoursHelp =>
      'Em horas-operador onde os operadores ditam o ritmo: ali, cada hora aberta conta uma vez por pessoa no turno, e um setup ocupa a equipe inteira.';

  @override
  String summaryPaceSetter(String name, String available) {
    return 'Medido em $name, o centro de trabalho mais carregado, que tem $available disponíveis neste período.';
  }

  @override
  String get summaryPaceSetterClock =>
      'É tempo de relógio, não as horas-operador da sua linha abaixo, porque um takt é o tempo entre dois pedidos.';

  @override
  String get summaryPaceSetterOneMachine =>
      'É o tempo de uma só máquina: a sua linha abaixo soma várias, e o takt configurado também é o de uma.';

  @override
  String get summaryTaktConfigured => 'Takt configurado';

  @override
  String get summaryTaktConfiguredHelp =>
      'O takt para o qual esta linha está configurada, resolvido no centro de trabalho que dita o ritmo.';

  @override
  String get summaryTaktRaw => 'Takt de demanda bruto';

  @override
  String summaryTaktRawHelp(String orders) {
    return 'Tempo disponível sobre $orders pedidos no período. O que um visitante espera.';
  }

  @override
  String get summaryTaktAdjusted => 'Takt de demanda ajustado por equivalência';

  @override
  String summaryTaktAdjustedHelp(String equivalents) {
    return 'Tempo disponível sobre $equivalents equivalentes de peça no período. O que realmente importa com um mix variado: um pedido que vale dois takts conta em dobro.';
  }

  @override
  String get actionImport => 'Importar';

  @override
  String importTitle(String file) {
    return 'Importar de $file';
  }

  @override
  String get importSheet => 'Planilha';

  @override
  String get importMapping => 'As colunas deles para as nossas';

  @override
  String get importNotMapped => 'Sem vínculo';

  @override
  String importColumnNumber(String n) {
    return 'Coluna $n';
  }

  @override
  String importUnmapped(String columns) {
    return 'Nada encontrado para: $columns. Esses valores vão ficar como estão.';
  }

  @override
  String get importPreview => 'O que vai entrar';

  @override
  String importCountOk(String count) {
    return '$count linhas prontas';
  }

  @override
  String importCountSkipped(String count) {
    return '$count ignoradas';
  }

  @override
  String importCountWarned(String count) {
    return '$count para conferir';
  }

  @override
  String importPreviewTruncated(String count) {
    return 'e mais $count linhas';
  }

  @override
  String importAccept(String count) {
    return 'Importar $count Linhas';
  }

  @override
  String importDone(String count) {
    return '$count linhas importadas.';
  }

  @override
  String importFailed(String error) {
    return 'Nada foi importado: $error';
  }

  @override
  String importUnreadable(String error) {
    return 'Não foi possível ler o arquivo: $error';
  }

  @override
  String get importUnreadableType =>
      'só é possível importar arquivos .xlsx, .csv e .txt.';

  @override
  String get importUnreadableNotWorkbook =>
      'não é uma pasta de trabalho .xlsx. Se for um arquivo .xls antigo ou tiver senha, salve-o antes como .xlsx sem senha.';

  @override
  String get importUnreadableDamaged =>
      'a pasta de trabalho está danificada ou incompleta. Abra-a no seu programa de planilhas e salve-a de novo.';

  @override
  String get importUnreadableTooLarge =>
      'a pasta de trabalho é grande demais. Salve uma cópia só com a planilha a importar.';

  @override
  String get importEmpty =>
      'Esse arquivo não tem linhas abaixo de uma linha de cabeçalho.';

  @override
  String get importIssueMissingPart => 'Sem número de peça';

  @override
  String get importIssueDuplicatePart =>
      'Esta peça aparece duas vezes no arquivo';

  @override
  String get importIssueNeedBeforeMaterial =>
      'Necessária antes de o material chegar';

  @override
  String get fieldNote => 'Observação';

  @override
  String get exceptions => 'Exceções de calendário';

  @override
  String get exceptionNew => 'Nova Exceção';

  @override
  String get exceptionsEmpty =>
      'Nenhuma. A planta segue seu padrão de turnos em todo dia útil.';

  @override
  String get exceptionsHelp =>
      'Feriados, paradas e horas extras. Vence o escopo mais específico, então uma parada de toda a planta pode ser anulada abrindo um centro de trabalho naquele sábado.';

  @override
  String get exceptionKindNonWorking => 'Fechado';

  @override
  String get exceptionKindExtraWorking => 'Horas Extras';

  @override
  String get exceptionScope => 'Aplica-se a';

  @override
  String get exceptionScopePlant => 'Toda a planta';

  @override
  String get exceptionScopeHelp =>
      'Um grupo pode ser escolhido em Centro de trabalho; é salvo como uma exceção por membro.';

  @override
  String get exceptionOperatorsHelp =>
      'Quem está em cada turno naquele dia. Um zero fecha o turno.';

  @override
  String get exceptionDeleteTitle => 'Excluir esta exceção?';

  @override
  String get flowEndpointRename => 'Renomear extremidade';

  @override
  String get demandProject => 'Projeto';

  @override
  String get demandDeleteAll => 'Excluir Todos os Pedidos';

  @override
  String get demandDeleteAllBody =>
      'Todos os pedidos da sequência vão embora. As peças e seus tempos de processo ficam.';

  @override
  String get stepCycleTime => 'T/C de takt';

  @override
  String get demandParts => 'Peças';

  @override
  String get demandSequence => 'Sequência';

  @override
  String get demandPartNumber => 'Número da peça';

  @override
  String get demandDescription => 'Descrição';

  @override
  String get demandTotal => 'Total';

  @override
  String get demandBatchSize => 'Tamanho do lote';

  @override
  String get demandBatchNumber => 'N.º do lote';

  @override
  String get demandBatchNumberHelp =>
      'Seu próprio identificador para este lote desta peça — como a papelada o chamar. Texto livre: nada faz correspondência por ele, repetidos são permitidos e pode ficar em branco. Aparece no plano de produção para que uma ordem impressa seja encontrada no seu sistema.';

  @override
  String get demandNeedDate => 'Data necessária';

  @override
  String get demandMaterialDate => 'Data do material';

  @override
  String get demandMaterialDateHelp => 'opcional';

  @override
  String get demandUnbound => 'sem vínculo';

  @override
  String get demandTimesHelp =>
      'Por peça. Digite 30:00:00, 1.5h, 90min ou 2d; um número sem unidade é lido como horas. Deixe a célula vazia quando a peça não passa pelo passo.';

  @override
  String get demandSequenceHelp =>
      'A ordem em que a planta vai produzir. Nada a reordena além de você.';

  @override
  String get demandNoSteps =>
      'Este fluxo ainda não tem passos de processo, então não há contra o que custear uma peça.';

  @override
  String get demandNeedsPart => 'Adicione uma peça antes de adicionar pedidos.';

  @override
  String get demandPartDeleteBody =>
      'Os tempos de processo vão junto, e todos os pedidos dela saem da sequência.';

  @override
  String get takt => 'Takt';

  @override
  String get taktUnit => 'Unidade';

  @override
  String get taktPeriodDeleteTitle => 'Excluir este período de takt?';

  @override
  String get unitDays => 'dias';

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
      'Excluir este período de programação?';

  @override
  String get scheduleShifts => 'Turnos';

  @override
  String get scheduleOperatorsPerShift => 'Operadores por turno';

  @override
  String get scheduleOperatorsHelp =>
      'Quantas pessoas há em cada turno. Um zero fecha aquele turno. Se mais pessoas terminam antes é uma propriedade do tipo do centro de trabalho, não deste número: ative “Os Operadores Ditam o Ritmo” em Recursos › Tipos de centro de trabalho, ou a equipe apenas abre o turno.';

  @override
  String get availability => 'Disponibilidade';

  @override
  String get rework => 'Retrabalho';

  @override
  String get occupation => 'Ocupação';

  @override
  String get workcentersTabEmpty =>
      'Adicione etapas ao fluxo para programar seus centros de trabalho aqui.';

  @override
  String workcentersTabPattern(String shifts) {
    return 'Padrão de turnos: $shifts';
  }

  @override
  String get scheduleIssueEmpty =>
      'Nenhum período definido. Nada aqui pode ser calculado até existir pelo menos um.';

  @override
  String scheduleIssueOverlap(String from, String to) {
    return 'Dois períodos cobrem $from até $to.';
  }

  @override
  String scheduleIssueGap(String from, String to) {
    return 'Nenhum período cobre $from até $to.';
  }

  @override
  String scheduleIssueInverted(String from, String to) {
    return 'Um período termina ($to) antes de começar ($from).';
  }

  @override
  String get periodPrevious => 'Período anterior';

  @override
  String get periodNext => 'Próximo período';

  @override
  String get periodMonth => 'Mês';

  @override
  String get periodQuarterly => 'Trimestre';

  @override
  String get periodSemesterly => 'Semestre';

  @override
  String get periodYearly => 'Ano';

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
      'O takt ou o dimensionamento mudam dentro deste período. O mapa mostra a situação do primeiro dia.';

  @override
  String get footerTaktHelp =>
      'O ritmo da linha de produção neste período — um pedido sai da linha a cada takt.';

  @override
  String get footerProcessTimeHelp =>
      'A soma do tempo de processo de todas as etapas. Somente tempo que agrega valor; a espera não entra.';

  @override
  String get footerLeadTimeHelp =>
      'Tempo de processo mais todas as esperas entre etapas — quanto uma ordem leva para atravessar o fluxo.';

  @override
  String get footerPceHelp =>
      'Eficiência do ciclo de processo: tempo de processo ÷ lead time. A parcela do tempo decorrido que agrega valor.';

  @override
  String get flowSourceEquivalent => 'Equivalente do fluxo';

  @override
  String get flowSourceSinglePart => 'Um item (requer demanda)';

  @override
  String get flowSourceWeighted =>
      'Todas as variantes, ponderadas (requer demanda)';

  @override
  String get exportPdf => 'Exportar PDF';

  @override
  String get flowShowing => 'Mostrando';

  @override
  String get flowSupplier => 'Fornecedor';

  @override
  String get flowCustomer => 'Cliente';

  @override
  String get flowFitToScreen => 'Ajustar à Tela';

  @override
  String get flowZoomIn => 'Ampliar';

  @override
  String get flowZoomOut => 'Reduzir';

  @override
  String get flowAddStep => 'Adicionar etapa';

  @override
  String flowInsertBefore(String step) {
    return 'Inserir uma etapa antes de $step';
  }

  @override
  String get stepProcessTimeShort => 'T/C';

  @override
  String get stepChangeoverShort => 'Troca';

  @override
  String get availabilityShort => 'Disp.';

  @override
  String get occupationShort => 'Ocup.';

  @override
  String get flowLadderWaiting => 'Espera';

  @override
  String get flowLadderWorking => 'Processo';

  @override
  String get flowStepTarget => 'Centro de trabalho ou pool';

  @override
  String get flowStepTargetHelp =>
      'Uma etapa executa em exatamente um. Um pool envia cada ordem para o membro que ficar livre primeiro.';

  @override
  String get flowNodeNotes => 'Notas';

  @override
  String get flowMoveLeft => 'Mover para antes';

  @override
  String get flowMoveRight => 'Mover para depois';

  @override
  String get flowDeleteNodeTitle => 'Remover este nó do fluxo?';

  @override
  String get stepProcessTime => 'Tempo de processo';

  @override
  String get stepSetup => 'Preparação';

  @override
  String get stepTeardown => 'Desmontagem';

  @override
  String get stepSetupHelp =>
      'Preparar o centro de trabalho para uma ordem, em horas em que ele pode ser usado, como os tempos de processo. Com 80% de disponibilidade, 1 hora ocupa 1 hora e 15 minutos de relógio.';

  @override
  String get stepTeardownHelp =>
      'Desmontar o centro de trabalho depois de uma ordem. Cobrada junto com a preparação da ordem seguinte, porque se é necessária depende do que vem a seguir.';

  @override
  String get stepSamePart => 'Mesma peça';

  @override
  String get stepSamePartHelp =>
      'Quanto da preparação e da desmontagem ainda é cobrado quando a ordem anterior era da mesma peça. 0% torna uma repetição gratuita; 100% significa que agrupar não economiza nada.';

  @override
  String get stepChangeover => 'Troca';

  @override
  String get laneCapacity => 'Capacidade da pista (ordens)';

  @override
  String get laneCapacityHelp =>
      'Quantas ordens cabem aqui. Deixe em branco para ilimitado. Quando está cheia, o centro de trabalho anterior não consegue largar a ordem terminada e para, que é como o congestionamento sobe pela linha. Diferente das peças acima: aquele número é o que está aqui hoje, este é o que o chão permite.';

  @override
  String get workcenterParallelCapacity => 'Ordens ao mesmo tempo';

  @override
  String get workcenterParallelCapacityHelp =>
      'Quantas ordens este centro de trabalho processa em paralelo. Uma é uma única máquina. Acima de uma são unidades independentes, cada uma pagando suas próprias trocas de referência — e o dobro da capacidade em tudo que é medido, salvo onde os operadores ditam o ritmo: ali a capacidade é a equipe. Use um pool quando as máquinas forem realmente separadas e você quiser ver qual fez o quê.';

  @override
  String get studyStartBuffer => 'Margem de início (dias corridos)';

  @override
  String get studyStartBufferHelp =>
      'Margem adicional antes do início calculado. Uma simulação começa na data de necessidade da primeira ordem, menos o lead time teórico dela, menos isto. Dias corridos, porque atrasos acontecem com a planta aberta ou não.';

  @override
  String get studyPaceSetter => 'Marca-passo';

  @override
  String get studyPaceSetterHelp =>
      'O centro de trabalho cujo relógio define a cadência de liberação, e cuja pista decide quando outra ordem pode entrar. Deixe em automático para usar a etapa mais carregada.';

  @override
  String get studyPaceSetterAutomatic => 'Automático — a etapa mais carregada';

  @override
  String studyPaceSetterLost(String target) {
    return '$target — não está mais neste fluxo';
  }

  @override
  String get studyPaceSetterDeleted => 'Centro de trabalho ou pool excluído';

  @override
  String get simBlocked => 'Bloqueado';

  @override
  String get simBlockedHelp =>
      'Tempo que o centro de trabalho passou segurando uma ordem terminada porque a pista seguinte estava cheia. Não conta como ocupado: um centro de trabalho travado está ocupado e não produz nada.';

  @override
  String get simEmptySlotLaneFull => 'Pista cheia';

  @override
  String get stepOperators => 'Operadores';

  @override
  String get stepEquivalentTime => 'Takt time específico do processo';

  @override
  String get stepEquivalentFollowsTakt => 'Segue o takt';

  @override
  String get stepEquivalentHelp =>
      'O takt próprio desta etapa, usado pelo equivalente do fluxo no lugar do takt da linha. Onde centros de trabalho vizinhos do mesmo tipo dividem o seu trabalho, este também é preenchido até ele, no mapa, no Resumo e em uma corrida, a menos que seja o último deles, que fica com o resto. Deixe em branco para seguir o takt da linha. Preencha quando um takt inteiro distorceria o balanceamento — uma inspeção que vale só uma fração dele. Dias são dias produtivos deste centro de trabalho, então 1 dia equivale a um dia de takt.';

  @override
  String get stepProblemUnbound =>
      'Nenhum centro de trabalho ou pool selecionado.';

  @override
  String get stepProblemArchived =>
      'O centro de trabalho foi arquivado ou excluído.';

  @override
  String get stepProblemNoSchedule =>
      'Nenhum período de programação cobre este mês.';

  @override
  String get stepProblemEmptyPool => 'Este pool não tem membros.';

  @override
  String stepPoolMembers(String count) {
    return 'Pool · $count centros de trabalho';
  }

  @override
  String get inventoryModeQuantity => 'Peças';

  @override
  String get inventoryModeDuration => 'Espera Fixa';

  @override
  String get inventoryPieces => 'Peças em espera';

  @override
  String get inventoryPiecesHelp =>
      'Contadas como dias de estoque: peças ÷ o tamanho de lote médio dos pedidos deste estudo × takt do período exibido. Um takt cobre um pedido inteiro.';

  @override
  String get inventoryWait => 'Espera';

  @override
  String get inventoryWaitHelp =>
      'Aqui um dia são 24 horas. Se essas horas passam no relógio ou apenas enquanto a planta opera é o botão abaixo.';

  @override
  String get footerProcessTime => 'Tempo de processo';

  @override
  String get footerLeadTime => 'Lead time (dias úteis)';

  @override
  String get footerLeadTimeRunning => 'Lead time (dias corridos)';

  @override
  String get footerLeadTimeRunningHelp =>
      'O lead time em dias úteis × 7 ÷ os dias que o padrão de turnos trabalha por semana: 1,4 de segunda a sexta, 1 se trabalha todos os dias. É um número de planeamento, não uma medição: uma simulação percorre o calendário real de cada centro de trabalho, portanto os dois podem divergir e a corrida é o que aconteceu.';

  @override
  String get footerPce => 'Eficiência de processo';

  @override
  String exportGenerated(String build, String timestamp) {
    return 'FlowMap $build · gerado em $timestamp';
  }

  @override
  String exportSaved(String path) {
    return 'Salvo em $path';
  }

  @override
  String get simFilterStudies => 'Estudos';

  @override
  String get simFilterCells => 'Células';

  @override
  String get simFilterLines => 'Linhas';

  @override
  String get simFilterPeriod => 'Período';

  @override
  String get simFilterPeriodHelp =>
      'Seleciona as ordens pela data de necessidade — a única das datas de uma ordem que nunca está vazia, portanto uma ordem que a corrida nunca completou continua a aparecer no seu período. A utilização e o tempo bloqueado dos centros de trabalho continuam a descrever a corrida inteira, porque a corrida não guarda o que seria preciso para os limitar.';

  @override
  String get simFilterPeriodStart => 'Primeiro mês';

  @override
  String get simFilterPeriodEnd => 'Último mês';

  @override
  String get simFilterAll => 'todos';

  @override
  String get simFilterProjects => 'Projetos';

  @override
  String get simFilterParts => 'Números de peça';

  @override
  String get simFilterOrders => 'Ordens';

  @override
  String get simFilterOrdersHint => 'ex.: 5, 12';

  @override
  String get simFilterNoProject => '(sem projeto)';

  @override
  String simFilterOrdersEachStudy(int count) {
    return 'Os números de ordem se repetem em cada estudo — há $count estudos à vista';
  }

  @override
  String get simFilterClear => 'Limpar Filtros';

  @override
  String get simWorkcentersWholeRun =>
      'Utilização e Bloqueado descrevem a corrida inteira — a corrida não guarda o que seria preciso para limitar o tempo aberto. As demais colunas seguem o filtro.';

  @override
  String get simulationRun => 'Simular';

  @override
  String get simulationRunning => 'Executando…';

  @override
  String get dispatchFifo => 'FIFO — por chegada';

  @override
  String get dispatchLifo => 'LIFO';

  @override
  String get dispatchEarliestDueDate => 'Data de necessidade mais próxima';

  @override
  String get dispatchShortestProcessing => 'Menor tempo de processo';

  @override
  String get simulationNoStudies =>
      'Nenhum estudo está selecionado para simular';

  @override
  String get simulationNoStudiesHelp =>
      'Marque um estudo na barra lateral. Vários estudos de uma mesma linha são cenários de uma só realidade, então uma execução leva no máximo um de cada.';

  @override
  String get simProblemNoTakt =>
      'Nenhum período de takt cobre o dia em que este estudo começaria.';

  @override
  String get simProblemNoOrders =>
      'A sequência de demanda está vazia — não há o que liberar.';

  @override
  String get simProblemUnboundStep =>
      'Uma etapa não aponta para nenhum centro de trabalho, ou seu grupo está vazio.';

  @override
  String get simProblemNoPaceSetter =>
      'Nenhuma etapa pode ditar o ritmo das liberações: todas estão sem vínculo.';

  @override
  String get simWarningPaceSetterLost =>
      'O marca-passo escolhido não está mais neste fluxo, então o ritmo do estudo é definido automaticamente.';

  @override
  String get simulationNeverRun => 'Ainda não há nenhuma execução';

  @override
  String get simulationNeverRunHelp =>
      'Simular executa todos os estudos selecionados contra um único modelo da planta, de modo que as ordens de uma linha realmente atrasam as de outra.';

  @override
  String simulationAbortHorizon(String count) {
    return 'A demanda excede a capacidade. $count ordens nunca foram concluídas, e a execução foi abandonada em vez de seguir indefinidamente.';
  }

  @override
  String get simulationAbortNothingToRun =>
      'Nada pôde começar: o calendário de todos os centros de trabalho está fechado, ou nenhum estudo tinha uma primeira ordem custeável.';

  @override
  String simulationUndelivered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ordens nunca foram entregues',
      one: '1 ordem nunca foi entregue',
    );
    return '$_temp0 e a execução não tinha mais nada a fazer. Verifique se o calendário de takt terminou antes de todas as ordens abrirem, se um centro de trabalho ainda necessário não volta a abrir e se pistas cheias deixaram centros de trabalho bloqueando uns aos outros.';
  }

  @override
  String get simOnTimeDelivery => 'Entregas no prazo';

  @override
  String simOnTimeOfOrders(String onTime, String orders) {
    return '$onTime de $orders ordens no prazo';
  }

  @override
  String get simOnTimeHelp =>
      'Uma ordem está no prazo quando termina na data de necessidade ou antes, a qualquer hora desse dia. Contado sobre todas as ordens, não apenas as entregues: uma ordem que nunca saiu não está no prazo, diga o que disser a data de necessidade.';

  @override
  String get simDelivered => 'Entregues';

  @override
  String simDeliveredOf(String delivered, String orders) {
    return '$delivered de $orders';
  }

  @override
  String get simAverageFloat => 'Folga média';

  @override
  String get simAverageFloatHelp =>
      'Do fim da ordem ao final da data de necessidade, na média das ordens que terminaram. Positivo é adiantado, com essa margem a favor; negativo é esse atraso. Uma ordem que nunca terminou não tem folga e fica de fora daqui; acima ela continua contando como atrasada.';

  @override
  String get simAverageLeadTime => 'Lead time médio';

  @override
  String get simAverageLeadTimeHelp =>
      'Tempo de relógio dentro do fluxo, da liberação até a última etapa.';

  @override
  String get simTheoreticalLeadTime => 'Lead time teórico';

  @override
  String get simTheoreticalLeadTimeHelp =>
      'O que estas ordens levariam atravessando a planta como ela está — o trabalho, um setup completo em cada etapa que visitam e o estoque parado em cada fila — percorrido desde a liberação de cada ordem pelos calendários reais.';

  @override
  String get simLeadTimeEfficiency => 'Eficiência do lead time';

  @override
  String get simLeadTimeEfficiencyHelp =>
      'Teórico ÷ real. Acima de 100% o fluxo esperou menos do que o padrão prevê; abaixo de 100% esperou mais. As ordens de aquecimento — liberadas antes da primeira entrega da sua linha, quando o fluxo ainda estava vazio — ficam de fora.';

  @override
  String get simEmptySlots => 'Janelas de liberação vazias';

  @override
  String get compareStudiesDifference => 'Diferenças entre estudos';

  @override
  String get compareOccupation => 'Ocupação';

  @override
  String get compareLine => 'Célula e linha';

  @override
  String get compareSameStudy => 'Escolha dois estudos diferentes.';

  @override
  String get compareNeedsTwo =>
      'Comparar precisa de dois estudos da mesma célula e linha';

  @override
  String get compareNeedsTwoHelp =>
      'Duplique um estudo, mude a cópia, inclua a cópia na simulação no lugar do original e simule. Cada estudo é comparado na sua corrida mais recente.';

  @override
  String compareDifferentBuilds(String before, String after) {
    return 'Estas corridas foram feitas por versões diferentes do FlowMap ($before e $after). Uma mudança no aplicativo pode mexer nos números tanto quanto uma mudança na fábrica.';
  }

  @override
  String get compareUnstamped => 'não registrada';

  @override
  String get compareNoInputs =>
      'Nenhuma entrada registrada nas duas corridas difere. Alterações num fluxo, na sua demanda ou na sua capacidade não são guardadas como entradas da corrida — se os dois estudos diferem numa delas, essa é a diferença.';

  @override
  String get compareResults => 'Resultados';

  @override
  String get compareChange => 'Variação';

  @override
  String get compareInput => 'Entrada';

  @override
  String get compareDispatch => 'Despacho';

  @override
  String comparePoints(String delta) {
    return '$delta p.p.';
  }

  @override
  String get simReport => 'Relatório de simulação';

  @override
  String get simReportExport => 'Relatório PDF';

  @override
  String get simReportInputs => 'Entradas';

  @override
  String get simReportLateOrders => 'Ordens atrasadas';

  @override
  String get simReportNoneLate =>
      'Todas as ordens desta visão foram entregues no prazo.';

  @override
  String get simReportNotDelivered => 'Não entregue';

  @override
  String get simEmptySlotsHelp =>
      'Janelas que chegaram sem nada para colocar nelas: a cabeça da sequência ainda não tinha material, ou o fluxo já estava no limite de WIP. A sequência é o que está sob estudo, então uma janela vazia é contada em vez de consertada em silêncio.';

  @override
  String get simByQueue => 'Ordenado por tempo em fila';

  @override
  String get simByShare => 'Ordenado por peso no fluxo';

  @override
  String get simRankingsHelp =>
      'As duas classificações estão aqui porque a discordância entre elas é o diagnóstico: uma fila longa num centro de trabalho pouco ocupado é problema de sequenciamento, não de capacidade.';

  @override
  String get simQueue => 'Fila';

  @override
  String get simQueueAverage => 'Fila média';

  @override
  String get simVisits => 'Visitas';

  @override
  String get simChangeovers => 'Setups';

  @override
  String get utilization => 'Utilização';

  @override
  String get simUtilizationHelp =>
      'Tempo ocupado ÷ tempo aberto observado nesta execução. Não é o mesmo que ocupação, que é requerido ÷ disponível antes de simular: onde as duas discordam, o sequenciamento ou a falta de alimentação atrapalhou.';

  @override
  String get simContributed => 'Fila + processo + bloqueio';

  @override
  String get simShareOfFlow => 'Peso no fluxo';

  @override
  String get simPerPart => 'Por número de peça';

  @override
  String get simOrders => 'Ordens';

  @override
  String get simOnTime => 'No prazo';

  @override
  String get simNothingRanked => 'Nenhum centro de trabalho executou nada.';

  @override
  String simRunSpan(String start, String end) {
    return '$start → $end';
  }

  @override
  String get simEarlierRuns => 'Execuções anteriores';

  @override
  String simRunLabel(String timestamp, String rule) {
    return '$timestamp · $rule';
  }

  @override
  String get simulationRunFailed => 'Não foi possível concluir a simulação';

  @override
  String get simProductionPlanHelp =>
      'As linhas seguem a ordem da sequência, que é também a ordem de liberação: o motor libera sempre a partir do início da sequência e nunca a reordena. Colunas em branco são de uma simulação anterior ao registro delas.';

  @override
  String get simPlanOrder => 'Ordem';

  @override
  String get simPlanOrderStart => 'Início';

  @override
  String get simPlanOrderEnd => 'Fim';

  @override
  String get simPlanTakt => 'Takt';

  @override
  String get simPlanTheoreticalLeadTime => 'LT teórico';

  @override
  String get simPlanActualLeadTime => 'LT real';

  @override
  String get simPlanLeadTimeEfficiency => 'Eficiência';

  @override
  String get simRunQueuesMixed => 'misto';

  @override
  String get simRunRulesMixed => 'Regras mistas.';

  @override
  String simRunQueueRow(String name, String rule) {
    return '$name: $rule';
  }

  @override
  String get simRunDeleteBody =>
      'A execução e tudo o que ela registrou são apagados. Os estudos com que foi feita ficam intactos.';

  @override
  String get simGanttView => 'Gantt';

  @override
  String get simGanttEmpty =>
      'Esta execução não registrou nenhum passo, então não há o que desenhar.';

  @override
  String get simGanttGapHelp =>
      'Uma barra é o centro de trabalho comprometido com aquela ordem, incluindo as horas fechadas. Um vão é um centro de trabalho que não está processando: fechado ou sem material. Quanto desse vão estava sequer aberto é respondido na tabela de filas.';

  @override
  String simGanttOrder(String number) {
    return 'Ordem $number';
  }

  @override
  String get simGanttProject => 'Projeto';

  @override
  String get simGanttCommitted => 'Comprometida';

  @override
  String get simGanttTakt => 'Takt';

  @override
  String get simGanttProcess => 'Tempo de processo';

  @override
  String get simGanttWaited => 'Espera antes de começar';

  @override
  String get simGanttChangeover => 'Houve troca de referência para começá-la';

  @override
  String simScheduleTail(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count pedidos terminaram depois de $date usando o último calendário definido',
      one:
          '1 pedido terminou depois de $date usando o último calendário definido',
    );
    return '$_temp0';
  }

  @override
  String get simScheduleTailHelp =>
      'O calendário de takt ou o de algum centro de trabalho termina nessa data. Um centro de trabalho que passa do fim do seu calendário continua com o último período; uma linha que passa do seu último período de takt não libera mais pedidos. Não é um erro — uma simulação corre até o último pedido terminar — mas os números depois dessa data podem descrever uma capacidade que ninguém definiu. Estenda os períodos e simule de novo para confirmá-los.';

  @override
  String get settingsDisplay => 'Apresentação';

  @override
  String get settingsDateFormatHelp =>
      'Como as datas são escritas e lidas em toda a aplicação, incluindo a exportação para Excel. Independente do idioma da interface. Datas ISO são sempre aceitas ao digitar, qualquer que seja o formato escolhido.';

  @override
  String get dateFormatLocale => 'Seguir o idioma do sistema';

  @override
  String get dateFormatDayMonthYear => 'Dia/mês/ano';

  @override
  String get dateFormatMonthDayYear => 'Mês/dia/ano';

  @override
  String get dateFormatIso => 'Ano-mês-dia (ISO)';

  @override
  String simGanttLaneHolds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A pista comporta $count pedidos',
      one: 'A pista comporta 1 pedido',
    );
    return '$_temp0';
  }

  @override
  String get simGanttLaneUncapped => 'A pista não tem limite';

  @override
  String get simGanttStillWaiting =>
      'Ainda estava aqui ao terminar a simulação';

  @override
  String get simGanttRowsWorkcenters => 'Centros de trabalho';

  @override
  String get simGanttRowsWithLanes => 'Centros de trabalho + carris';

  @override
  String get simGanttRowsHelp =>
      'Se as faixas de fila entre centros de trabalho são desenhadas. Sem elas o gráfico lê-se como um fluxo; com elas, como uma fila.';

  @override
  String get simGanttZoomIn => 'Aproximar';

  @override
  String get simGanttZoomOut => 'Afastar';

  @override
  String simGanttFloored(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count barras desenhadas mais largas do que são',
      one: '1 barra desenhada mais larga do que é',
    );
    return '$_temp0';
  }

  @override
  String get simGanttFlooredHelp =>
      'Neste zoom esses passos são mais finos que um pixel, então são desenhados na largura mínima para continuarem visíveis. A posição é exata; a largura não. Ao aproximar, o aviso some.';

  @override
  String get exportExcel => 'Exportar para Excel';

  @override
  String get simExportRunSheet => 'Execução';

  @override
  String get flowQueueEdit => 'Definir a fila diante deste passo';

  @override
  String flowQueueShared(String target) {
    return 'Uma fila por centro de trabalho: todos os passos que alimentam $target esperam nesta, neste estudo e nos outros.';
  }

  @override
  String get flowQueueName => 'Nome';

  @override
  String get flowQueueType => 'Tipo de fila';

  @override
  String get flowQueueTypeHelp =>
      'Como o centro de trabalho seguinte escolhe a próxima ordem desta fila. Uma fila sem tipo é uma fila à qual ninguém deu uma regra; as quatro regras são disciplinas, e o mapa desenha cada uma diferente. A legenda da fila no mapa é este tipo e o centro de trabalho diante do qual ela está.';

  @override
  String get flowQueueStock => 'O que está aqui agora';

  @override
  String get queueTypeQueue => 'Fila — uma fila, sem regra';

  @override
  String get queueShortFifo => 'FIFO';

  @override
  String get queueShortLifo => 'LIFO';

  @override
  String get queueShortEarliestDueDate => 'EDD';

  @override
  String get queueShortShortestProcessing => 'SPT';

  @override
  String get queueShortQueue => 'Fila';

  @override
  String get queueTypeSupermarket => 'Supermercado — ainda não';

  @override
  String get flowBatchHelp =>
      'Quantas peças cada caixa custa. Os tempos de processo são por peça, então uma ordem de dez ocupa o centro de trabalho dez vezes mais — que é o que a simulação cobra. Deixe vazio para seguir as ordens que esta peça tem.';

  @override
  String get validationNumber => 'Digite um número';

  @override
  String get validationAboveZero => 'Digite um número maior que zero';

  @override
  String get simEmptySlotAwaitingMaterial => 'Aguardando material';

  @override
  String get simEmptySlotWipCap => 'Limite de WIP atingido';

  @override
  String get flowEndStockInbound => 'Estoque de matéria-prima';

  @override
  String get flowEndStockOutbound => 'Estoque de produto acabado';

  @override
  String get flowEndStockQuantity => 'Peças paradas aqui';

  @override
  String get flowEndStockHelp =>
      'Uma observação do que está hoje no chão de fábrica, em peças, mostrada como dias pelo takt do período em tela. Conta para o lead time e para os dias de estoque, e nada é despachado a partir dele: os pedidos são liberados por takt, não retirados de uma prateleira. Deixe em branco se ninguém contou.';

  @override
  String get flowEndStockNone => 'Não contado';

  @override
  String get stepBalancedMark => '⇄';

  @override
  String stepBalancedHelp(String type, String measured) {
    return 'Reequilibrado entre os centros de trabalho de $type vizinhos neste fluxo: cada um enche até o seu takt e o último fica com o resto, então mudar o takt move a divisão sem nenhuma outra edição. Aqui foram medidos $measured, e a tabela de demanda continua guardando esse valor.';
  }

  @override
  String get stepRebalance =>
      'Reequilibrar com centros de trabalho vizinhos do mesmo tipo';

  @override
  String get stepRebalanceHelp =>
      'Centros de trabalho do mesmo tipo lado a lado dividem o trabalho: cada um enche até o seu takt e o último fica com o resto, então mudar o takt move a divisão sem nenhuma outra edição. Desligue para fixar este centro de trabalho no que foi medido nele.';

  @override
  String stepRebalanceNoType(String name) {
    return '$name não tem tipo de centro de trabalho, então nada diz que ela é igual às vizinhas.';
  }

  @override
  String stepRebalanceNoNeighbour(String type) {
    return 'Nenhum passo vizinho compartilha o tipo $type.';
  }

  @override
  String get stepRebalanceNoWork =>
      'Esta peça não tem tempo aqui, então o centro de trabalho não divide trabalho.';

  @override
  String stepRebalanceOn(String type) {
    return 'Dividindo trabalho com os centros de trabalho $type vizinhos.';
  }

  @override
  String simRunTakt(String takt) {
    return 'Executado com $takt';
  }

  @override
  String simRunTaktChanges(String date) {
    return 'O takt mudou em $date, dentro desta simulação.';
  }

  @override
  String get simRunTaktMixed => 'misto';

  @override
  String flowTaktChanges(String from, String to, String date, String shown) {
    return 'Takt $from → $to em $date — mostrando $shown';
  }

  @override
  String simRunCadenceEnded(String study, String date, int count) {
    return '$study parou de abrir pedidos em $date: o calendário de takt termina aí e $count não abriram.';
  }

  @override
  String get settingsLanguageHelp =>
      'Em que idioma a aplicação é apresentada. Seguir o sistema usa o idioma do Windows.';

  @override
  String get settingsTheme => 'Aparência';

  @override
  String get settingsThemeHelp =>
      'Se a aplicação é apresentada em claro ou escuro. Seguir o sistema usa o modo de cor do Windows.';

  @override
  String get settingsThemeSystem => 'Seguir o sistema';

  @override
  String get settingsThemeLight => 'Claro';

  @override
  String get settingsThemeDark => 'Escuro';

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
    return 'Partilha trabalho com os centros de trabalho $type adjacentes. Preenchido até $filled de $capacity: com $rework% de retrabalho, esse conteúdo ocupa um takt inteiro.';
  }

  @override
  String stepRebalanceRemainder(String type, String filled, String capacity) {
    return 'Partilha trabalho com os centros de trabalho $type adjacentes. Eles enchem até ao seu takt e este fica com o que sobra: $filled, dentro das $capacity que cabem num takt.';
  }

  @override
  String stepRebalanceRemainderOver(
    String type,
    String filled,
    String capacity,
  ) {
    return 'Partilha trabalho com os centros de trabalho $type adjacentes. Eles enchem até ao seu takt e este fica com o que sobra: $filled, acima das $capacity que cabem num takt. O grupo precisa de mais do que os seus centros de trabalho têm.';
  }

  @override
  String get occupationView => 'Ocupação';

  @override
  String get occupationType => 'Tipo';

  @override
  String get occupationLine => 'Linha';

  @override
  String get occupationUngraphable =>
      'Esta simulação foi feita antes de a app registar quanto valia um mês de um centro de trabalho, por isso não pode ser desenhada. Volte a simular para obter o gráfico.';

  @override
  String get projectSettingsFloat => 'Limiares de folga';

  @override
  String get projectSettingsFloatHelp =>
      'Onde a matriz de folga fica vermelha e verde. Entre as duas, âmbar.';

  @override
  String get projectFloatRed => 'Vermelho em ou abaixo de (dias)';

  @override
  String get projectFloatGreen => 'Verde em ou acima de (dias)';

  @override
  String get projectFloatRedHelp =>
      'Uma encomenda com esta folga ou menos é desenhada a vermelho. 0 é uma encomenda entregue na própria data, no prazo e sem nenhuma; abaixo de 0 é atraso.';

  @override
  String get projectFloatGreenHelp =>
      'Uma encomenda com pelo menos esta folga é desenhada a verde.';

  @override
  String get floatMatrixTitle => 'Folga de entrega';

  @override
  String get floatMatrixHelp =>
      'As colunas são o mês da data de necessidade da encomenda; as linhas, a sua ordem nesse mês por data. As células são folga em dias: 0 é entregue na data, positivo é adiantado e negativo é atrasado.';

  @override
  String get floatMatrixUndelivered => 'Nunca entregue';

  @override
  String get floatMatrixEmpty =>
      'Nenhuma encomenda deste corte tem data de necessidade para situar.';

  @override
  String floatLegendRed(String days) {
    return '$days d ou menos';
  }

  @override
  String floatLegendAmber(String red, String green) {
    return 'Entre $red d e $green d';
  }

  @override
  String floatLegendGreen(String days) {
    return '$days d ou mais';
  }

  @override
  String get simTabOverview => 'Resumo';

  @override
  String get simTabPlan => 'Plano de produção';

  @override
  String get simPlanByStudy => 'Por Estudo';

  @override
  String get simPlanCombined => 'Combinado';

  @override
  String get simPlanStudy => 'Estudo';

  @override
  String get simPlanCell => 'Célula';

  @override
  String get simPlanLine => 'Linha';

  @override
  String get simRunCovers => 'Estudos nesta simulação';

  @override
  String get simRunCoversFiltered => 'excluído pelo filtro';

  @override
  String simRunMade(String date) {
    return 'Execução de $date.';
  }

  @override
  String simRunOrdersSpan(String start, String end) {
    return 'Ordens de $start a $end.';
  }

  @override
  String get simFilter => 'Filtrar';

  @override
  String get simFilterNothing => 'Todos os estudos, todas as peças';

  @override
  String get simFilterReset => 'Limpar';

  @override
  String get simFilterNoOrders => 'Nenhuma ordem atende a este filtro.';

  @override
  String get simOnTimeOfAll => 'das ordens entregues no prazo';

  @override
  String simOrdersLate(int late, String orders) {
    String _temp0 = intl.Intl.pluralLogic(
      late,
      locale: localeName,
      other: '$late de $orders ordens atrasaram',
      one: '1 de $orders ordens atrasou',
      zero: 'Nenhuma ordem atrasou',
    );
    return '$_temp0';
  }

  @override
  String simSquares(String orders, String onTime, String late) {
    return '$orders ordens: $onTime no prazo, $late atrasadas';
  }

  @override
  String simSquaresOnTime(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'No prazo, $count ordens',
      one: 'No prazo, 1 ordem',
    );
    return '$_temp0';
  }

  @override
  String simSquaresLate(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Atrasadas, $count ordens',
      one: 'Atrasada, 1 ordem',
    );
    return '$_temp0';
  }

  @override
  String simSquaresScale(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Um quadrado são $count ordens.',
      one: 'Um quadrado é uma ordem.',
    );
    return '$_temp0';
  }

  @override
  String simBottleneckIs(String name, String occupation) {
    return 'O gargalo é $name, a $occupation.';
  }

  @override
  String simOpenInGantt(String name) {
    return 'Abrir $name no Gantt';
  }

  @override
  String get simSeeOccupation => 'Ver a ocupação por mês';

  @override
  String get simulationRunFinished => 'A simulação terminou.';

  @override
  String simulationStudiesNotReady(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count estudos não estão prontos para simular',
      one: '1 estudo não está pronto para simular',
    );
    return '$_temp0';
  }

  @override
  String get occupationByWorkcenter => 'Por Centro de Trabalho';

  @override
  String get occupationByLine => 'Por Linha';

  @override
  String get occupationByType => 'Por Tipo';

  @override
  String get occupationWorkcenterType => 'Tipo de centro de trabalho';

  @override
  String get occupationUntyped => 'Sem tipo';

  @override
  String get occupationUnitPercent => '%';

  @override
  String get occupationUnitHours => 'Horas';

  @override
  String get occupationUnitGap => 'Diferença';

  @override
  String get occupationWorkcenter => 'Centro de trabalho';

  @override
  String get occupationAmberAbove => 'Âmbar acima de';

  @override
  String get occupationRedAbove => 'Vermelho acima de';

  @override
  String get occupationBands =>
      'Onde a grelha de ocupação passa a âmbar e a vermelho. Um centro de trabalho a que se pedem mais horas do que tem abertas está excedido por definição; a banda âmbar é a margem que resta para a troca que o próximo pedido traz.';

  @override
  String get occupationProcess => 'Processo';

  @override
  String get occupationRework => 'Retrabalho';

  @override
  String get occupationChangeover => 'Troca';

  @override
  String get occupationOutsideFilter => 'Fora do filtro';

  @override
  String occupationWorkcentersAggregated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count centros de trabalho agregados',
      one: '1 centro de trabalho agregado',
    );
    return '$_temp0';
  }

  @override
  String get occupationTipDemand => 'Demanda';

  @override
  String get occupationTipCapacity => 'Capacidade';

  @override
  String occupationHours(Object hours) {
    return '$hours h';
  }

  @override
  String get occupationTotal => 'TOTAL';

  @override
  String get occupationAllMonths => 'todos os meses exibidos';

  @override
  String get floatAverage => 'MÉD';

  @override
  String floatAverageHelp(Object days) {
    return '$days dias de folga em média.';
  }

  @override
  String get demandPasteHint =>
      'Digite um valor, ou cole um bloco do Excel com Ctrl+V.';

  @override
  String get occupationBandsTitle => 'Faixas de ocupação';

  @override
  String get documentsTitle => 'Projetos';

  @override
  String get documentsNone => 'Nenhum projeto aberto.';

  @override
  String get documentsOpen => 'Abrir…';

  @override
  String get documentsNew => 'Novo projeto…';

  @override
  String get documentsRecent => 'Recentes';

  @override
  String documentsIsOpen(String name) {
    return '$name está aberto';
  }

  @override
  String get documentsGoToProject => 'Ir para o projeto';

  @override
  String get documentsOpenNow => 'Aberto agora';

  @override
  String get documentsTakenHere =>
      'Este projeto já está aberto no FlowMap neste computador. Se o FlowMap fechou inesperadamente, o projeto se libera sozinho em até cinco minutos.';

  @override
  String get documentsMissing => 'Não encontrado neste momento';

  @override
  String get documentsMissingHelp =>
      'O ficheiro pode estar numa unidade não ligada. Não foi esquecido.';

  @override
  String get documentsForget => 'Remover desta lista';

  @override
  String get documentsClose => 'Fechar projeto';

  @override
  String documentsSaved(String time) {
    return 'Guardado $time';
  }

  @override
  String get documentsSaving => 'A guardar…';

  @override
  String get documentsSaveFailed => 'Não foi possível guardar';

  @override
  String get documentsSaveFailedHelp =>
      'As suas últimas alterações não estão no ficheiro e podem perder-se se fechar o projeto agora. Verifique se a unidade está ligada e se a pasta tem espaço e lhe permite adicionar ficheiros.';

  @override
  String get documentsSaveConflict => 'Ficheiro alterado fora';

  @override
  String get documentsSaveConflictHelp =>
      'O ficheiro deste projeto foi substituído enquanto estava aberto, por isso o FlowMap não o sobrescreve. O seu trabalho está seguro: ao fechar o projeto, ele é guardado como uma cópia à parte junto ao ficheiro.';

  @override
  String documentsConflictKept(String name) {
    return 'O ficheiro foi substituído enquanto o projeto estava aberto, por isso o seu trabalho foi guardado à parte como $name.';
  }

  @override
  String documentsTaken(String who) {
    return '$who tem este projeto aberto';
  }

  @override
  String get documentsTakenHelp =>
      'Apenas uma pessoa pode editar um projeto de cada vez. Tente novamente daqui a alguns minutos ou peça-lhe que o feche.';

  @override
  String get documentsConverted =>
      'O seu trabalho existente é agora um ficheiro de projeto.';

  @override
  String get documentsOpenFailed => 'Não foi possível abrir este ficheiro';

  @override
  String documentsOriginalKept(String name) {
    return 'Faltava algo no ficheiro deste projeto, por isso aparece agora como “?” ou foi retirado o que dependia disso. O ficheiro como estava é conservado como $name.';
  }

  @override
  String get documentsOriginalNotKept =>
      'As suas alterações não estão a ser guardadas. Falta algo no ficheiro deste projeto, e o FlowMap não conseguiu conservar uma cópia de como estava. Verifique se a pasta tem espaço e lhe permite adicionar ficheiros.';

  @override
  String documentsOpening(String name) {
    return 'A abrir $name…';
  }

  @override
  String get workingOnFile => 'Trabalhando no arquivo…';

  @override
  String get documentsCurrentUnsaved =>
      'Não foi possível guardar o projeto aberto, por isso continua aberto e nada mais foi aberto. Verifique se a pasta está acessível e tente novamente.';

  @override
  String documentsClosedToo(String name) {
    return 'Também foi preciso fechar $name. O seu trabalho nele está guardado: abra-o de novo para continuar.';
  }

  @override
  String documentsClosedTooCopy(String name, String copy) {
    return 'Também foi preciso fechar $name. O seu ficheiro foi substituído enquanto estava aberto, por isso o seu trabalho foi guardado à parte como $copy: abra esse ficheiro para continuar.';
  }

  @override
  String get resourcesNeedDocument => 'Abra um projeto para ver a sua fábrica';

  @override
  String get resourcesNeedDocumentHelp =>
      'Os centros de trabalho, células, linhas e padrões de turno pertencem a um projeto e viajam dentro do seu ficheiro.';

  @override
  String get resourcesNoWorkcenters =>
      'Adicione o seu primeiro centro de trabalho';

  @override
  String get resourcesNoWorkcentersHelp =>
      'Um projeto novo começa vazio. Comece por uma célula de produção e depois as suas linhas e centros de trabalho — ou abra um projeto existente e guarde uma cópia.';

  @override
  String get documentsSaveAs => 'Guardar uma cópia…';

  @override
  String get templatesEmpty => 'Ainda não há modelos';

  @override
  String get templatesEmptyHelp =>
      'Guarde um estudo como modelo e ele aparecerá aqui. Um modelo é o fluxo de um estudo, que pode aplicar a qualquer projeto: os seus centros de trabalho são associados pelo nome e o que faltar é criado.';

  @override
  String get templatesSaveStudy => 'Guardar como modelo…';

  @override
  String get templatesIncludeDemand => 'Incluir peças e sequência da procura';

  @override
  String get templatesSaved => 'Guardado como modelo';

  @override
  String get templatesSaveFailed => 'Não foi possível guardar o modelo';

  @override
  String get templatesApply => 'Aplicar a este projeto';

  @override
  String get templatesNeedDocument => 'Abra um projeto para aplicar um modelo';

  @override
  String templatesApplied(String study) {
    return 'Aplicado como $study';
  }

  @override
  String templatesAppliedDetail(int matched, int created) {
    return '$matched associados, $created criados';
  }

  @override
  String get templatesDelete => 'Eliminar modelo';

  @override
  String get templatesWithDemand => 'com procura';

  @override
  String get templatesNoDemand => 'apenas fluxo';

  @override
  String templatesStepCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count passos',
      one: '1 passo',
    );
    return '$_temp0';
  }

  @override
  String get navScaleTooltip => 'Escala da interface';

  @override
  String get navAbout => 'Acerca de';

  @override
  String get settingsAboutHelp =>
      'A versão, o guia do usuário e onde estão os arquivos';

  @override
  String get aboutBuild => 'Versão';

  @override
  String get aboutCopy => 'Copiar';

  @override
  String get aboutUnstamped =>
      'Esta versão foi empacotada sem etiqueta, pelo que as suas exportações não podem ser associadas a uma publicação.';

  @override
  String get aboutYourWork => 'Os seus projetos';

  @override
  String get aboutYourWorkHelp =>
      'Onde os projetos e modelos novos são guardados por omissão. Pode guardá-los onde quiser.';

  @override
  String get aboutAppData => 'Ficheiros do próprio FlowMap';

  @override
  String get aboutAppDataHelp =>
      'Definições, o registo de diagnóstico e os resultados de simulação. Os seus projetos não estão aqui.';

  @override
  String get aboutDiagnostics => 'Diagnóstico';

  @override
  String get aboutOpenFolder => 'Abrir pasta';

  @override
  String get documentsExample => 'Abrir o exemplo';

  @override
  String get documentsExampleHelp =>
      'Uma fábrica de exemplo, pronta para simular. Abre como a sua própria cópia, então nada do que mudar mexe no original.';

  @override
  String get documentsExampleFile => 'Exemplo do FlowMap.flowmap';

  @override
  String get aboutUserGuide => 'Guia do usuário';

  @override
  String get startupOpening => 'Abrindo seus dados…';

  @override
  String get startupOpeningHelp =>
      'A primeira abertura depois de uma atualização pode levar um minuto.';

  @override
  String get startupFailed => 'O FlowMap não conseguiu abrir os dados';

  @override
  String get startupFailedHelp =>
      'Nada foi apagado. Abra a pasta abaixo e envie o arquivo log.txt para quem lhe deu o FlowMap.';

  @override
  String startupFailedBackup(String file) {
    return 'Uma cópia dos seus dados de antes desta atualização está na mesma pasta: $file.';
  }

  @override
  String get startupCopyDetails => 'Copiar detalhes';

  @override
  String get startupRetry => 'Tentar novamente';

  @override
  String get aboutOpenLog => 'Abrir registo';

  @override
  String plantMoveTitle(String project, String plant) {
    return 'Mover $project para $plant?';
  }

  @override
  String plantMoveMatched(String plant, String names) {
    return 'Encontrado em $plant pelo nome: $names';
  }

  @override
  String plantMoveCreated(String plant, String from, String names) {
    return 'Não existe em $plant, então é copiado de $from: $names';
  }

  @override
  String plantMoveNothingCreated(String plant) {
    return '$plant já tem todos os nomes que este projeto usa, então nada é copiado.';
  }

  @override
  String plantMoveStudies(String count, String from) {
    return 'Estudos que vão junto: $count, com seus horários, takt, filas e exceções de calendário. $from fica como está.';
  }

  @override
  String get plantMoveConfirm => 'Mover projeto';

  @override
  String plantMoveDone(String plant) {
    return 'Movido para $plant.';
  }

  @override
  String get plantMoveFailed =>
      'Não foi possível mover o projeto, e nada foi alterado.';

  @override
  String get stepPanelStep => 'Etapa';

  @override
  String get stepPanelNew => 'Nova etapa';

  @override
  String stepPanelPlace(int number, int total) {
    return 'Etapa $number de $total';
  }

  @override
  String stepPanelBefore(String step) {
    return 'Antes de $step';
  }

  @override
  String get stepPanelPrevious => 'Etapa anterior';

  @override
  String get stepPanelNext => 'Próxima etapa';

  @override
  String get stepPanelMore => 'Mais opções da etapa';

  @override
  String get stepPanelClose => 'Fechar painel';

  @override
  String stepPanelQueue(String step) {
    return 'Fila antes de $step';
  }

  @override
  String stepPanelCalculated(String period) {
    return 'Calculado para $period';
  }

  @override
  String get stepSave => 'Salvar etapa';

  @override
  String get stepSaveFailed =>
      'Não foi possível salvar a etapa, e nada foi alterado. O que você digitou continua no painel.';

  @override
  String stepUnsavedTitle(String step) {
    return 'Salvar as alterações de $step?';
  }

  @override
  String get stepUnsavedBody => 'Elas ainda não foram salvas.';

  @override
  String get stepUnsavedInvalid =>
      'Elas ainda não foram salvas, e só poderão ser depois de corrigir os campos marcados em vermelho.';

  @override
  String get stepUnsavedDiscard => 'Descartar';

  @override
  String get stepUnsavedKeep => 'Continuar editando';
}
