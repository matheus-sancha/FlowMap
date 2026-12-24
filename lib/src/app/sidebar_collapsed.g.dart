// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sidebar_collapsed.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SidebarCollapsed)
final sidebarCollapsedProvider = SidebarCollapsedProvider._();

final class SidebarCollapsedProvider
    extends $NotifierProvider<SidebarCollapsed, bool> {
  SidebarCollapsedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sidebarCollapsedProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sidebarCollapsedHash();

  @$internal
  @override
  SidebarCollapsed create() => SidebarCollapsed();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$sidebarCollapsedHash() => r'7b2896661fec48804e2209c0ac82b41629fe5c4d';

abstract class _$SidebarCollapsed extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
