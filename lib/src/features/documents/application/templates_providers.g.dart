// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'templates_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Saving a template and applying one are **calls on this, not providers**
/// (field report, 2026-09-13). Saving was an auto-disposing `FutureProvider`
/// read once for its side effect, so by the time the file was written nothing
/// was listening and the provider had been disposed: refreshing the shelf
/// through its `ref` threw, the Templates screen kept the list it already had,
/// and the saved template never appeared. The caller refreshes the shelf
/// instead — see [refreshTemplateShelf].
///
/// Applying has one more reason: a provider keyed by the file hands back its
/// cached result, so applying the same template twice could quietly apply it
/// once.

@ProviderFor(templatesRepository)
final templatesRepositoryProvider = TemplatesRepositoryProvider._();

/// Saving a template and applying one are **calls on this, not providers**
/// (field report, 2026-09-13). Saving was an auto-disposing `FutureProvider`
/// read once for its side effect, so by the time the file was written nothing
/// was listening and the provider had been disposed: refreshing the shelf
/// through its `ref` threw, the Templates screen kept the list it already had,
/// and the saved template never appeared. The caller refreshes the shelf
/// instead — see [refreshTemplateShelf].
///
/// Applying has one more reason: a provider keyed by the file hands back its
/// cached result, so applying the same template twice could quietly apply it
/// once.

final class TemplatesRepositoryProvider
    extends
        $FunctionalProvider<
          TemplatesRepository,
          TemplatesRepository,
          TemplatesRepository
        >
    with $Provider<TemplatesRepository> {
  /// Saving a template and applying one are **calls on this, not providers**
  /// (field report, 2026-09-13). Saving was an auto-disposing `FutureProvider`
  /// read once for its side effect, so by the time the file was written nothing
  /// was listening and the provider had been disposed: refreshing the shelf
  /// through its `ref` threw, the Templates screen kept the list it already had,
  /// and the saved template never appeared. The caller refreshes the shelf
  /// instead — see [refreshTemplateShelf].
  ///
  /// Applying has one more reason: a provider keyed by the file hands back its
  /// cached result, so applying the same template twice could quietly apply it
  /// once.
  TemplatesRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'templatesRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$templatesRepositoryHash();

  @$internal
  @override
  $ProviderElement<TemplatesRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  TemplatesRepository create(Ref ref) {
    return templatesRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TemplatesRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TemplatesRepository>(value),
    );
  }
}

String _$templatesRepositoryHash() =>
    r'f4fdd84f3767a1b9cb25fe67be4f64fd8226cd64';

/// The templates on the shelf.

@ProviderFor(templates)
final templatesProvider = TemplatesProvider._();

/// The templates on the shelf.

final class TemplatesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<TemplateOnDisk>>,
          List<TemplateOnDisk>,
          FutureOr<List<TemplateOnDisk>>
        >
    with
        $FutureModifier<List<TemplateOnDisk>>,
        $FutureProvider<List<TemplateOnDisk>> {
  /// The templates on the shelf.
  TemplatesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'templatesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$templatesHash();

  @$internal
  @override
  $FutureProviderElement<List<TemplateOnDisk>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<TemplateOnDisk>> create(Ref ref) {
    return templates(ref);
  }
}

String _$templatesHash() => r'640f50fc197adee3230f742b6a0a53d15717cbaa';
