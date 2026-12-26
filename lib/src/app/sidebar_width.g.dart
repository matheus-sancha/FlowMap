// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sidebar_width.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SidebarWidth)
final sidebarWidthProvider = SidebarWidthProvider._();

final class SidebarWidthProvider
    extends $NotifierProvider<SidebarWidth, double> {
  SidebarWidthProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sidebarWidthProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sidebarWidthHash();

  @$internal
  @override
  SidebarWidth create() => SidebarWidth();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(double value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<double>(value),
    );
  }
}

String _$sidebarWidthHash() => r'de29757e85b49ec6e9c63e96065966ef6d20c6e8';

abstract class _$SidebarWidth extends $Notifier<double> {
  double build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<double, double>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<double, double>,
              double,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
