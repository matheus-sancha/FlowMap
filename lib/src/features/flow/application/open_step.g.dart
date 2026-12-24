// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'open_step.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The step the panel under a study's map is open on, or null while it is closed.
///
/// **One, so there is one form and one marked box.** Held outside the map because
/// a box, a link and *Add step* in the row over it all open the same panel.

@ProviderFor(OpenStep)
final openStepProvider = OpenStepFamily._();

/// The step the panel under a study's map is open on, or null while it is closed.
///
/// **One, so there is one form and one marked box.** Held outside the map because
/// a box, a link and *Add step* in the row over it all open the same panel.
final class OpenStepProvider extends $NotifierProvider<OpenStep, PanelTarget?> {
  /// The step the panel under a study's map is open on, or null while it is closed.
  ///
  /// **One, so there is one form and one marked box.** Held outside the map because
  /// a box, a link and *Add step* in the row over it all open the same panel.
  OpenStepProvider._({
    required OpenStepFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'openStepProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$openStepHash();

  @override
  String toString() {
    return r'openStepProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  OpenStep create() => OpenStep();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PanelTarget? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PanelTarget?>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is OpenStepProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$openStepHash() => r'814e26b80c61711e850ef37d54ce9c1e78bd46ce';

/// The step the panel under a study's map is open on, or null while it is closed.
///
/// **One, so there is one form and one marked box.** Held outside the map because
/// a box, a link and *Add step* in the row over it all open the same panel.

final class OpenStepFamily extends $Family
    with
        $ClassFamilyOverride<
          OpenStep,
          PanelTarget?,
          PanelTarget?,
          PanelTarget?,
          String
        > {
  OpenStepFamily._()
    : super(
        retry: null,
        name: r'openStepProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The step the panel under a study's map is open on, or null while it is closed.
  ///
  /// **One, so there is one form and one marked box.** Held outside the map because
  /// a box, a link and *Add step* in the row over it all open the same panel.

  OpenStepProvider call(String studyId) =>
      OpenStepProvider._(argument: studyId, from: this);

  @override
  String toString() => r'openStepProvider';
}

/// The step the panel under a study's map is open on, or null while it is closed.
///
/// **One, so there is one form and one marked box.** Held outside the map because
/// a box, a link and *Add step* in the row over it all open the same panel.

abstract class _$OpenStep extends $Notifier<PanelTarget?> {
  late final _$args = ref.$arg as String;
  String get studyId => _$args;

  PanelTarget? build(String studyId);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<PanelTarget?, PanelTarget?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PanelTarget?, PanelTarget?>,
              PanelTarget?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
