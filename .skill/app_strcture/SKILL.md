---
name: flutter-offline-bloc-architecture
description: Architecture and code standards for an offline-only Flutter app using BLoC, a local SQLite (sqflite) service layer, ScreenUtil, AppBlocProviders, common_methods and a single-role feature-based structure. No API or mock services. Reusable in any project.
---

# Offline-Only Flutter BLoC Architecture Skill

This skill defines the architectural standards, code structure and conventions for building **offline-only** Flutter apps with a **Single-Role Feature-based Layered Architecture**. It uses **BLoC** for state management, a **Local Service Layer** (on-device database) for persistence, and **AppBlocProviders** for global dependency injection.

> [!IMPORTANT]
> **This is an offline-only project.**
> - **NEVER** add `ApiClient`, `Dio`, `http`, `ApiException`, `AppUrls`, API response models, or any network call.
> - **NEVER** create `mock_*_api_service.dart` files. There is no backend to mock; the local database is the real source of truth.
> - **NEVER** create `NoInternet` or `UnAuthorized` states, token handling, or login-expiry dialogs unless the user explicitly asks for local PIN/lock features.
> - All data is read from and written to the **on-device database** (sqflite) and **local preferences** (`shared_preferences`).

## Architectural Overview

```
lib/
├── core/
│   └── providers/
│       └── app_bloc_providers.dart      # Central Global BLoC Registration
├── data/
│   └── models/                          # Plain Dart data models (DB <-> object mapping)
│       └── <feature>/
│           └── <feature>_model.dart
├── service/
│   └── local_service/
│       ├── app_database.dart            # Singleton sqflite DB: open, create tables, migrations
│       ├── local_exception.dart         # Structured local/database exceptions
│       └── <feature>/
│           └── <feature>_local_service.dart   # Feature CRUD / query methods
├── ui/
│   ├── widgets/                         # Shared Reusable Global Widgets
│   │   ├── app_button.dart
│   │   └── app_text_view.dart           # Mandatory Reusable Text Widget
│   └── pages/                           # Screen pages
│       └── <feature_name>/
│           ├── <feature_name>_page.dart
│           ├── bloc/
│           │   ├── <feature_name>_bloc.dart
│           │   ├── <feature_name>_event.dart
│           │   └── <feature_name>_state.dart
│           └── widgets/                 # Feature-Specific Screen Widgets ONLY
│               └── <feature_name>_<widget_name>.dart
└── util/
    ├── app_color.dart
    ├── app_constants.dart
    ├── app_db_constants.dart            # Table names, column names, DB version
    ├── app_route.dart
    ├── app_sp.dart                      # Shared Preferences (settings, flags, simple values)
    └── common_methods.dart              # Shared Reusable Helper Functions
```

**Key differences from an API-integrated structure:**

| API project | Offline project |
|---|---|
| `data/api/<feature>/*_response.dart` | `data/models/<feature>/<feature>_model.dart` |
| `service/api_service/` (+ `api_client`, `api_exception`) | `service/local_service/` (+ `app_database`, `local_exception`) |
| `<feature>_api_service.dart` | `<feature>_local_service.dart` |
| `mock_<feature>_api_service.dart` | **Not used** |
| `app_url.dart` | `app_db_constants.dart` |
| `app_sp.dart` stores auth token | `app_sp.dart` stores settings and flags only |
| States: `NoInternet`, `UnAuthorized` | **Not used** |

---

## 1. Global BLoC Provider Registration (`app_bloc_providers.dart`)

- Every newly created BLoC **MUST** be registered in `AppBlocProviders` (`lib/core/providers/app_bloc_providers.dart`) inside the `MultiBlocProvider` `providers` list under its feature section comment (e.g., `// Dashboard`, `// Orders`, `// Products`, `// Settings`).

#### Registration Template:
```dart
// Under appropriate feature section inside AppBlocProviders
BlocProvider<FeatureBloc>(
  create: (_) => FeatureBloc(),
),
```

### Global BLoC State Management & Page Reset Rules
Because global BLoCs stay alive in memory across page navigation, UI pages MUST manually reset pagination counters (`page = 1`) and flags (`isFetching = false`) in `initState()` and during pull-to-refresh, to prevent loading stale page chunks on fresh screen entry.

```dart
@override
void initState() {
  super.initState();
  _scrollController.addListener(_onScroll);

  // 1. Obtain global BLoC reference
  final bloc = context.read<FeatureBloc>();

  // 2. Reset BLoC pagination properties manually
  bloc.page = 1;
  bloc.isFetching = false;

  // 3. Clear local UI lists if maintaining local lists to avoid duplicates
  // featureItems.clear();

  // 4. Dispatch new fetch event for page 1
  bloc.add(const FetchFeatureData());
}
```

---

## 2. Common & Reusable Utility Methods (`common_methods.dart`)

Before writing custom helper functions in UI widgets, **ALWAYS** check and reuse existing utilities in `lib/util/common_methods.dart`. Typical helpers (add only if missing, never duplicate):

- **`getStatusColors(status)`**: Returns `(Color textColor, Color bgColor, String text)` record for status badges.
- **`formatDate(dateStr)`**: Formats ISO date string to `dd MMM yyyy`.
- **`formatDateTime(dateTimeStr)`**: Formats ISO datetime string to `dd MMM yyyy HH:mm`.
- **`getInitials(name)`**: Extracts uppercase 1 or 2 letter initials from a full name.
- **`showExitDialog(context)`**: Prompts exit confirmation dialog.
- **`showConfirmDeleteDialog(context)`**: Standard confirmation before deleting local records.
- **`showAppSnackBar(context, message)`**: Standard success/error snackbar.

> There is **no** `showUnauthorizedDialog` in an offline app.

---

## 3. Local Service & Persistence Layer Standards

### 3.1 Database Constants (`lib/util/app_db_constants.dart`)
- Centralize the database name, version, **table names and column names** here. Never hard-code SQL strings or column names inside feature services, blocs or UI.

```dart
class AppDbConstants {
  static const String dbName = 'app_database.db';
  static const int dbVersion = 1;

  // Tables
  static const String tableProducts = 'products';

  // Common columns
  static const String colId = 'id';
  static const String colName = 'name';
  static const String colCategory = 'category_name';
  static const String colCreatedAt = 'created_at';
}
```

### 3.2 Database Singleton (`lib/service/local_service/app_database.dart`)
- A single `AppDatabase` singleton owns the `Database` instance: opening, `onCreate` (create ALL tables), `onUpgrade` (versioned migrations).
- Feature services get the database from `AppDatabase().database`. They never open their own connection.
- Schema changes **MUST** bump `AppDbConstants.dbVersion` and add a migration step in `onUpgrade`. Never edit an already-released `onCreate` schema without a migration.

```dart
class AppDatabase {
  AppDatabase._internal();
  static final AppDatabase _instance = AppDatabase._internal();
  factory AppDatabase() => _instance;

  Database? _db;

  Future<Database> get database async {
    _db ??= await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    final path = join(dir, AppDbConstants.dbName);
    return openDatabase(
      path,
      version: AppDbConstants.dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE ${AppDbConstants.tableProducts} (
            ${AppDbConstants.colId} INTEGER PRIMARY KEY AUTOINCREMENT,
            ${AppDbConstants.colName} TEXT NOT NULL,
            ${AppDbConstants.colCategory} TEXT,
            ${AppDbConstants.colCreatedAt} TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // if (oldVersion < 2) { await db.execute('ALTER TABLE ...'); }
      },
    );
  }
}
```

### 3.3 Local Exceptions (`lib/service/local_service/local_exception.dart`)
- Replaces `ApiException`. Feature services catch low-level database errors and rethrow as `LocalException` with a user-friendly `message`.

```dart
class LocalException implements Exception {
  final String message;
  final Object? cause;
  const LocalException(this.message, {this.cause});

  @override
  String toString() => message;
}
```

### 3.4 Feature Local Services (`lib/service/local_service/<feature>/<feature>_local_service.dart`)
- One local service class per feature, with typed `Future<...>` methods for CRUD and queries.
- Production-grade from day one: **no mock classes, no `useMock` flags, no fake delays.**
- **Filtering and pagination happen in SQL** (`WHERE ... LIKE`, `LIMIT`, `OFFSET`), not by loading everything into memory and filtering in Dart.
- Use **parameterized queries** (`whereArgs`). Never string-interpolate user input into SQL.
- Map rows to models using the model's `fromMap` here, in the service layer only.
- Wrap database calls in `try/catch` and throw `LocalException` on failure.
- Use `batch` / `transaction` for multi-row or multi-table writes so data stays consistent.
- Log with `debugPrint` only in debug mode; never log sensitive personal data.

#### Pattern Template:
```dart
class FeatureLocalService {
  Future<List<FeatureModel>> fetchFeatureList({
    String search = "",
    String category = "",
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final db = await AppDatabase().database;

      final where = <String>[];
      final args = <Object?>[];

      if (search.trim().isNotEmpty) {
        where.add('${AppDbConstants.colName} LIKE ?');
        args.add('%${search.trim()}%');
      }
      if (category.isNotEmpty && category != "All") {
        where.add('${AppDbConstants.colCategory} = ?');
        args.add(category);
      }

      final rows = await db.query(
        AppDbConstants.tableFeature,
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: args.isEmpty ? null : args,
        orderBy: '${AppDbConstants.colCreatedAt} DESC',
        limit: perPage,
        offset: (page - 1) * perPage,
      );

      return rows.map(FeatureModel.fromMap).toList();
    } catch (e) {
      throw LocalException("Unable to load data", cause: e);
    }
  }

  Future<int> insertFeature(FeatureModel item) async {
    try {
      final db = await AppDatabase().database;
      return await db.insert(AppDbConstants.tableFeature, item.toMap());
    } catch (e) {
      throw LocalException("Unable to save data", cause: e);
    }
  }

  Future<void> updateFeature(FeatureModel item) async {
    try {
      final db = await AppDatabase().database;
      await db.update(
        AppDbConstants.tableFeature,
        item.toMap(),
        where: '${AppDbConstants.colId} = ?',
        whereArgs: [item.id],
      );
    } catch (e) {
      throw LocalException("Unable to update data", cause: e);
    }
  }

  Future<void> deleteFeature(int id) async {
    try {
      final db = await AppDatabase().database;
      await db.delete(
        AppDbConstants.tableFeature,
        where: '${AppDbConstants.colId} = ?',
        whereArgs: [id],
      );
    } catch (e) {
      throw LocalException("Unable to delete data", cause: e);
    }
  }
}
```

### 3.5 Seed / Default Data
- If the app needs initial data (categories, sample items, default settings), insert it in `AppDatabase.onCreate` (or a dedicated `seed_data.dart` called from `onCreate`). **Do not** fake it through a mock service.

### 3.6 Data Models (`lib/data/models/<feature>/<feature>_model.dart`)
- Plain Dart classes (immutable fields, `const` constructors where possible) representing one table row.
- Each model provides `factory X.fromMap(Map<String, Object?> map)` and `Map<String, Object?> toMap()`, **used only by the local service layer** (see 5.5 for the Map rule in UI).
- Keep null-safety explicit; store dates as ISO-8601 strings and booleans as `0/1` integers, converting in `fromMap/toMap`.
- Extend `Equatable` for models used in lists and state comparisons.

```dart
class FeatureModel extends Equatable {
  final int? id;
  final String name;
  final String? categoryName;
  final DateTime createdAt;

  const FeatureModel({
    this.id,
    required this.name,
    this.categoryName,
    required this.createdAt,
  });

  factory FeatureModel.fromMap(Map<String, Object?> map) => FeatureModel(
        id: map[AppDbConstants.colId] as int?,
        name: map[AppDbConstants.colName] as String,
        categoryName: map[AppDbConstants.colCategory] as String?,
        createdAt: DateTime.parse(map[AppDbConstants.colCreatedAt] as String),
      );

  Map<String, Object?> toMap() => {
        if (id != null) AppDbConstants.colId: id,
        AppDbConstants.colName: name,
        AppDbConstants.colCategory: categoryName,
        AppDbConstants.colCreatedAt: createdAt.toIso8601String(),
      };

  @override
  List<Object?> get props => [id, name, categoryName, createdAt];
}
```

- **Strict Prohibition on Modifying Existing Models Without Approval**:
  - **NEVER** modify, rename fields of, or refactor an existing model class that already maps to a released table **without explicit user approval**.
  - If a model change is needed (new column, type change, null-safety fix):
    1. **DO NOT** change the file automatically.
    2. Explain clearly **why** the model (and the table schema/migration) needs to change.
    3. Wait for the user's explicit approval, then update the model, `dbVersion` and the `onUpgrade` migration together.

### 3.7 Local Preferences (`lib/util/app_sp.dart`)
- `AppSp` wraps `shared_preferences` for **small, simple values only**: onboarding-seen flag, theme mode, language, last-selected filter, etc.
- Never store lists of business records in preferences. Those belong in the database.

---

## 4. State Management Layer (BLoC) Standards

Each feature under `lib/ui/pages/<feature_name>/bloc/` consists of 3 files utilizing `part` and `part of`:

> [!IMPORTANT]
> **Single BLoC per Screen / Feature Rule**:
> - **DO NOT create a separate new BLoC** if a screen/feature already has an existing BLoC (`<feature_name>_bloc.dart`, `<feature_name>_event.dart`, `<feature_name>_state.dart`).
> - **ALWAYS** update/extend the existing screen BLoC when adding a new database action for that same screen by adding:
>   1. The new `Event` class in `<feature_name>_event.dart`.
>   2. The new `State` class(es) in `<feature_name>_state.dart`.
>   3. The `on<NewEvent>()` handler in `<feature_name>_bloc.dart`.
> - Only create a new BLoC directory and files for an entirely **new screen/feature** that does not already have a BLoC.

> [!IMPORTANT]
> **Strict Clean BLoC & Event Standards**:
> 1. **Clean BLoC States**: `FeatureLoaded` MUST only carry the essential data (`FeatureLoaded(this.items)`). Never clutter states with transient UI interaction variables.
> 2. **Standard Fetch Event**: Define a clean primary `FetchFeatureData` event accepting direct filter arguments (`search`, `category`). Avoid unnecessary extra boolean flags or event redirection (`add(...)` inside the BLoC).
> 3. **Write events are separate, explicit events**: `AddFeature`, `UpdateFeature`, `DeleteFeature`, each with a matching success/failure state.

### A. Event (`<feature_name>_event.dart`)
- Abstract base event extending `Equatable`.
- Subclasses define actions with `props`, **without** an `Event` suffix (e.g., `FetchFeatureData`, `AddFeature`, `DeleteFeature`).

```dart
part of '<feature_name>_bloc.dart';

abstract class FeatureEvent extends Equatable {
  const FeatureEvent();

  @override
  List<Object?> get props => [];
}

class FetchFeatureData extends FeatureEvent {
  final String search;
  final String category;

  const FetchFeatureData({
    this.search = "",
    this.category = "All",
  });

  @override
  List<Object?> get props => [search, category];
}

class AddFeature extends FeatureEvent {
  final FeatureModel item;
  const AddFeature(this.item);

  @override
  List<Object?> get props => [item];
}

class DeleteFeature extends FeatureEvent {
  final int id;
  const DeleteFeature(this.id);

  @override
  List<Object?> get props => [id];
}
```

### B. State (`<feature_name>_state.dart`)
- Standardized lifecycle extending `Equatable`, **without** a `State` suffix:
  - `FeatureInitial`, `FeatureLoading`, `FeatureLoaded`, `FeatureEmpty` (optional, when the list is empty), `FeatureError`.
  - Write results: `FeatureActionSuccess(message)` (one-off side effect after add/update/delete).
- **No** `FeatureNoInternet` and **no** `FeatureUnAuthorized`.

```dart
part of '<feature_name>_bloc.dart';

abstract class FeatureState extends Equatable {
  const FeatureState();

  @override
  List<Object?> get props => [];
}

class FeatureInitial extends FeatureState {}
class FeatureLoading extends FeatureState {}
class FeatureLoaded extends FeatureState {
  final List<FeatureModel> items;
  const FeatureLoaded(this.items);

  @override
  List<Object?> get props => [items];
}
class FeatureError extends FeatureState {
  final String errorMessage;
  const FeatureError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}
class FeatureActionSuccess extends FeatureState {
  final String message;
  const FeatureActionSuccess(this.message);

  @override
  List<Object?> get props => [message];
}
```

### C. BLoC Logic (`<feature_name>_bloc.dart`)
- Controls pagination state variables (`page`, `isFetching`).
- Depends on the feature **local service**, injected through the constructor with a real default: `_localService = localService ?? FeatureLocalService()`.
- Uses `bloc_concurrency` (`restartable()`) for fetch/search events to drop superseded queries.
- Error handling is simple and local:
  - `LocalException` → emit `FeatureError(e.message)`
  - any other error → emit `FeatureError("Something went wrong")`

```dart
class FeatureBloc extends Bloc<FeatureEvent, FeatureState> {
  final FeatureLocalService _localService;
  int page = 1;
  bool isFetching = false;

  FeatureBloc({FeatureLocalService? localService})
      : _localService = localService ?? FeatureLocalService(),
        super(FeatureInitial()) {
    on<FetchFeatureData>((event, emit) async {
      page = 1;
      emit(FeatureLoading());

      try {
        final items = await _localService.fetchFeatureList(
          search: event.search,
          category: event.category,
          page: page,
        );
        emit(FeatureLoaded(items));
        page++;
      } on LocalException catch (e) {
        emit(FeatureError(e.message));
      } catch (_) {
        emit(const FeatureError("Something went wrong"));
      }
    }, transformer: restartable());

    on<AddFeature>((event, emit) async {
      try {
        await _localService.insertFeature(event.item);
        emit(const FeatureActionSuccess("Added successfully"));
      } on LocalException catch (e) {
        emit(FeatureError(e.message));
      } catch (_) {
        emit(const FeatureError("Something went wrong"));
      }
    });

    on<DeleteFeature>((event, emit) async {
      try {
        await _localService.deleteFeature(event.id);
        emit(const FeatureActionSuccess("Deleted successfully"));
      } on LocalException catch (e) {
        emit(FeatureError(e.message));
      } catch (_) {
        emit(const FeatureError("Something went wrong"));
      }
    });
  }
}
```

> After a write succeeds, the **UI** (in a `BlocListener` on `FeatureActionSuccess`) re-dispatches `FetchFeatureData(...)` with the current filters to refresh the list. Do not chain `add(...)` inside the BLoC.

---

## 5. UI Layer & Widget Organization Standards (`<feature_name>_page.dart`)

> [!IMPORTANT]
> **MANDATORY `appTextView` & Typography Sizing Rules**:
> - **NEVER use raw Flutter `Text(...)` widgets directly** anywhere in page layouts, cards, or custom widgets.
> - **ALWAYS use `appTextView(...)`** from `lib/ui/widgets/app_text_view.dart` for all text elements across the entire app.
> - **Standard Sizing & Weight Standards (DO NOT use oversized or heavy text)**:
>   - **Page / Screen Main Titles**: `20.sp` to `22.sp`, `FontWeight.w600` (or `w700` for primary page headers).
>   - **Section & Card Titles**: `15.sp` to `16.sp`, `FontWeight.w600`.
>   - **List Tile Titles & Button Text**: `13.sp` to `14.sp`, `FontWeight.w600`.
>   - **Body Text & Field Values**: `13.sp` to `14.sp`, `FontWeight.w500` or `w400`.
>   - **Subtitles & Supporting Text**: `11.sp` to `12.sp`, `FontWeight.w400` or `w500`.
>   - **Small Labels & Metadata**: `10.sp` to `11.sp`, `FontWeight.w500`.
>   - *Avoid excessive font weights (`w700` / `w800`) on small body elements or list items.*

- **Direct UI Event Dispatching**:
  - UI dispatches `FetchFeatureData` directly when searching or selecting filters:
    - Search: `context.read<FeatureBloc>().add(FetchFeatureData(search: query, category: _selectedCategory));`
    - Category select: `context.read<FeatureBloc>().add(FetchFeatureData(search: _searchQuery, category: category));`

- **UI & BLoC Consumer Separation (`BlocConsumer`, `BlocBuilder`, `BlocListener`)**:
  - **`BlocListener`**: Strictly for one-off side effects (SnackBar on `Error`, SnackBar + list refresh on `ActionSuccess`, navigation pushes/pops).
  - **`BlocBuilder` / `BlocConsumer` `builder`**: Renders the screen UI based on state (`Loading`, `Loaded`, `Error`, `Empty`).
  - **Local UI Interaction State**: Active search text, selected category, bottom navigation index, form field values, etc. **MUST be managed in the UI `StatefulWidget` or local widget state**, keeping the BLoC clean and fast.

- **Common / Global Widgets (`lib/ui/widgets/`)**:
  - Widgets shared across multiple pages (e.g., `app_button.dart`, `app_text_view.dart`, `loader_widget.dart`, `empty_state_widget.dart`).
- **Screen-Specific Widgets (`lib/ui/pages/<feature_name>/widgets/`)**:
  - Widgets used ONLY on that screen.
  - **DO NOT** clutter the main page file with private `_buildXxx()` helper methods for large components. Extract them into dedicated widget files under `widgets/`.

- **StatefulWidget Standards**:
  - `ScrollController` listener for pagination (triggers at `maxScrollExtent - 200`). It still applies, since SQL `LIMIT/OFFSET` paging keeps large local lists fast.
  - Debounce search input using `Timer` (300-500ms).
  - Use `BlocConsumer` to separate side effects (`listener`) from UI rendering (`builder`).
  - **Responsive Layout**: `flutter_screenutil` extensions (`.w`, `.h`, `.sp`, `.r`).
  - **Empty & Error States**: Every list screen MUST handle `Loading`, `Empty` (friendly message + optional "Add" action) and `Error` (message + retry button that re-dispatches `FetchFeatureData`).

### 5.5 Strict Prohibition on Generic Map (`Map<String, dynamic>`) Usage in UI
- **DO NOT** use generic `Map<String, dynamic>`, `toMap()`, or `fromMap()` for UI state, screen data passing, or BLoC state/events.
- `fromMap` / `toMap` are allowed **only** inside `lib/data/models/` and `lib/service/local_service/` for database row mapping.
- **ALWAYS** pass data between screens, widgets and BLoCs using strongly-typed models, constructor parameters or argument classes.

---

## 6. Offline-Specific Rules

1. **Data integrity**: Validate inputs in the UI/BLoC before writing (required fields, numeric ranges, duplicates). Use database constraints (`NOT NULL`, `UNIQUE`) as a second line of defense.
2. **Transactions**: Any operation touching multiple rows or tables (e.g., order + order items, stock deduction) MUST run inside `db.transaction(...)`.
3. **No blocking the UI**: All DB calls are `async`. For heavy work (large imports/exports, report generation) use `compute()` or isolates.
4. **Backup & restore** (when needed): Export/import the `.db` file or a JSON dump via the device file system and share sheet. Keep this logic in a dedicated `backup_local_service.dart`, never inside a page.
5. **Migrations are mandatory**: Every released schema change = `dbVersion` bump + `onUpgrade` step. Users must never lose data on app update.
6. **Sensitive data**: If PINs/passwords are stored locally, use `flutter_secure_storage` (not plain `shared_preferences` or plain DB columns) and store only hashes where possible.
7. **Images/files**: Store file **paths** in the DB and the files themselves in the app documents directory (`path_provider`), not as BLOBs, unless they are tiny.
8. **Reactive refresh**: Prefer re-dispatching `FetchFeatureData` after writes. Do not introduce streams/watchers unless the user asks.

---

## 7. Checklist for Implementing New Features

1. [ ] **Common Methods Check**: Inspect `lib/util/common_methods.dart` to reuse existing date/time formatters, status color mapping, initials extraction and dialogs before adding duplicate logic.
2. [ ] **DB Constants**: Add table/column names to `lib/util/app_db_constants.dart`.
3. [ ] **Schema**: Add the `CREATE TABLE` to `AppDatabase.onCreate`. If the app is already released, bump `dbVersion` and add an `onUpgrade` migration.
4. [ ] **Data Model**: Create `lib/data/models/<feature>/<feature>_model.dart` with `fromMap` / `toMap` / `Equatable`.
5. [ ] **Local Service**: Create `lib/service/local_service/<feature>/<feature>_local_service.dart` with SQL-based filtering, pagination (`LIMIT/OFFSET`), parameterized queries and `LocalException` wrapping. **No mock service.**
6. [ ] **BLoC Folder Creation**: Create `lib/ui/pages/<feature>/bloc/` with `_bloc.dart`, `_event.dart`, `_state.dart`. Keep states clean (`FeatureLoaded(this.items)`). Reuse the existing BLoC if the screen already has one.
7. [ ] **BLoC Provider Registration**: Register the new BLoC in `lib/core/providers/app_bloc_providers.dart` under the appropriate feature section.
8. [ ] **Widget Modularization**:
   - Global widgets → `lib/ui/widgets/`.
   - Screen-specific widgets → `lib/ui/pages/<feature>/widgets/`.
9. [ ] **UI Implementation**: Build a `StatefulWidget` in `lib/ui/pages/<feature>/<feature>_page.dart` with `BlocConsumer`, ScreenUtil scaling, loading/empty/error handling, post-write list refresh in `listener`, direct `FetchFeatureData` dispatching, page reset in `initState()`, and **ONLY `appTextView(...)` for all text elements**.
10. [ ] **Offline Review**: Confirm no network packages or API/mock files were introduced, writes are transactional where needed, and no `Map<String, dynamic>` leaks into UI/BLoC.

---

## 8. Recommended Packages (Offline)

- `flutter_bloc`, `bloc_concurrency`, `equatable`: state management
- `sqflite`, `path`: local database (use `sqflite_common_ffi` for desktop/tests)
- `shared_preferences`: simple settings/flags
- `flutter_secure_storage`: only if sensitive values must be stored
- `path_provider`: app documents directory for files/backups
- `flutter_screenutil`: responsive sizing
- `intl`: date/number formatting

> Do **not** add `dio`, `http`, `retrofit`, `connectivity_plus` or any networking package.
