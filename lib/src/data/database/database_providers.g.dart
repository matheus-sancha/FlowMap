// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The one database connection, open for the life of the process.

@ProviderFor(appDatabase)
final appDatabaseProvider = AppDatabaseProvider._();

/// The one database connection, open for the life of the process.

final class AppDatabaseProvider
    extends $FunctionalProvider<AppDatabase, AppDatabase, AppDatabase>
    with $Provider<AppDatabase> {
  /// The one database connection, open for the life of the process.
  AppDatabaseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appDatabaseProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appDatabaseHash();

  @$internal
  @override
  $ProviderElement<AppDatabase> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AppDatabase create(Ref ref) {
    return appDatabase(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppDatabase value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppDatabase>(value),
    );
  }
}

String _$appDatabaseHash() => r'59cce38d45eeaba199eddd097d8e149d66f9f3e1';

/// The same database, for reading the open document out of it.
///
/// **What is read through this is read again when another document is loaded**,
/// and is loading until it has been (DESIGN.md §16.25). A load fills every table
/// and each stream then answers in its own time, so one that merely emitted again
/// would leave a figure of the new document beside one of the old.

@ProviderFor(DocumentDatabase)
final documentDatabaseProvider = DocumentDatabaseProvider._();

/// The same database, for reading the open document out of it.
///
/// **What is read through this is read again when another document is loaded**,
/// and is loading until it has been (DESIGN.md §16.25). A load fills every table
/// and each stream then answers in its own time, so one that merely emitted again
/// would leave a figure of the new document beside one of the old.
final class DocumentDatabaseProvider
    extends $NotifierProvider<DocumentDatabase, AppDatabase> {
  /// The same database, for reading the open document out of it.
  ///
  /// **What is read through this is read again when another document is loaded**,
  /// and is loading until it has been (DESIGN.md §16.25). A load fills every table
  /// and each stream then answers in its own time, so one that merely emitted again
  /// would leave a figure of the new document beside one of the old.
  DocumentDatabaseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'documentDatabaseProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$documentDatabaseHash();

  @$internal
  @override
  DocumentDatabase create() => DocumentDatabase();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppDatabase value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppDatabase>(value),
    );
  }
}

String _$documentDatabaseHash() => r'aeb8f6e27ac3398c246b0d5f2aadaf351e2be3a6';

/// The same database, for reading the open document out of it.
///
/// **What is read through this is read again when another document is loaded**,
/// and is loading until it has been (DESIGN.md §16.25). A load fills every table
/// and each stream then answers in its own time, so one that merely emitted again
/// would leave a figure of the new document beside one of the old.

abstract class _$DocumentDatabase extends $Notifier<AppDatabase> {
  AppDatabase build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AppDatabase, AppDatabase>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AppDatabase, AppDatabase>,
              AppDatabase,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
