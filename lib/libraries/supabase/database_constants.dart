// coverage:ignore-file
/// Centralized database table and column name constants.
///
/// This file contains all database table names and column names used across
/// the application. This ensures consistency and makes it easier to maintain
/// database schema changes in the future.
///
/// When adding new tables or columns, add them here first, then reference
/// them in your data sources and repositories.
class DatabaseConstants {
  // Private constructor to prevent instantiation
  DatabaseConstants._();

  // Table names
  static const String costEstimatesTable = 'cost_estimates';
  static const String costEstimationLogsTable = 'cost_estimate_logs';
  static const String costItemsTable = 'cost_items';
  static const String projectsTable = 'projects';
  static const String projectMembersTable = 'project_members';

  /// The people an estimate of a project can be prepared for or sent to.
  static const String projectContactsTable = 'project_contacts';

  /// The companies the signed-in user belongs to.
  static const String companiesTable = 'companies';

  /// The company name a user chose for their documents.
  static const String letterheadNameColumn = 'letterhead_name';
  static const String searchHistoryTable = 'search_history';
  static const String tagsTable = 'tags';

  /// The contractor's personal saved-rate book. RLS gates access to rows
  /// the caller has no company membership in at all; for a caller who
  /// belongs to more than one company, [companyIdColumn] is what actually
  /// scopes a read to one of them.
  static const String yourRatesTable = 'your_rates';

  /// View exposing exactly one row per consent type: the highest version whose
  /// `effective_from` has passed.
  ///
  /// The database owns both rules — highest version wins, and a version dated
  /// in the future is not yet in force — so a scheduled publication goes live
  /// on its own without a client release. The client never selects the
  /// underlying `consent_versions` table: working out which row is current is
  /// not a decision it should be making.
  static const String currentConsentVersionsView = 'current_consent_versions';

  /// Published consent versions as replicated to the device.
  ///
  /// The base table rather than [currentConsentVersionsView], which the sync
  /// stream cannot carry: a view has no replication identity, and the view's
  /// `effective_from <= now()` predicate is fired by no row change. The local
  /// data source applies those rules itself. The remote path still reads the
  /// view — it goes over PostgREST, where the database can evaluate them.
  static const String consentVersionsTable = 'consent_versions';

  /// The append-only log of the signed-in user's consent decisions, as
  /// replicated to the device. Scoped to that one user by the sync stream.
  static const String userConsentsTable = 'user_consents';

  /// Device-only table holding the signed-in user's company id between app
  /// launches. Never synced: `company_users` has no sync access.
  static const String currentCompanyTable = 'current_company';

  /// Device-only table of Your rates defaults the server refused.
  static const String yourRateRefusalsTable = 'your_rate_refusals';

  /// Device-only table of cost lines the server refused for good.
  static const String costItemRefusalsTable = 'cost_item_refusals';

  /// Table storing per-user project search history. Fully isolated from
  /// [searchHistoryTable] (which serves Global Search) — neither feature reads
  /// from nor writes to the other's table.
  static const String projectSearchHistoryTable = 'project_search_history';

  // RPC function names
  static const String globalSearchRpcFunction = 'global_search';
  static const String searchSuggestionsRpcFunction = 'get_search_suggestions';

  /// The RPC that returns the project owners the caller can filter by.
  ///
  /// The backend scopes the result to owners (project creators) of projects
  /// the authenticated caller can access; identity is derived from the
  /// Supabase auth session JWT, so no explicit user id param is required.
  static const String projectOwnersRpcFunction = 'get_project_owners';

  /// RPC that sets one top-level key of the signed-in user's
  /// `users.user_preferences` and keeps every other key as stored.
  ///
  /// Takes `p_key` and `p_value` and returns the updated `users` row, or no
  /// row when the caller has no profile. The caller is found through the
  /// auth session, so no user id param is required.
  static const String mergeUserPreferencesRpcFunction =
      'merge_user_preferences';

  /// RPC returning up to 10 personalized project-search suggestion terms for
  /// the authenticated user. Backend enforces `user_id == auth.uid()` and
  /// raises `42501` on mismatch.
  static const String projectSearchSuggestionsRpcFunction =
      'get_project_search_suggestions';

  /// The RPC that returns the caller's own `company_id` from
  /// `company_users` (CA-710), or null when no `company_users` row exists
  /// yet for them (e.g. the signup trigger hasn't run). `SECURITY DEFINER`
  /// on the backend, scoped internally to the caller's own auth id — no
  /// explicit user id param is required or accepted.
  static const String getMyCompanyIdRpcFunction = 'get_my_company_id';

  /// The RPC that returns the caller's company id, creating the caller's
  /// personal company first when none exists (CA-1262). Safe to call twice:
  /// the second call returns the same company. `SECURITY DEFINER` on the
  /// backend, scoped internally to the caller's own auth id.
  static const String ensureMyCompanyRpcFunction = 'ensure_my_company';

  /// Parameter name for the `user_id` argument of
  /// [projectSearchSuggestionsRpcFunction].
  static const String projectSearchSuggestionsUserIdParam = 'user_id';

  // RPC param values
  /// The scope value passed to the [globalSearchRpcFunction] RPC to restrict
  /// results to the dashboard context (projects, estimations, members).
  static const String globalSearchDashboardScope = 'dashboard';

  // global_search RPC defaults
  /// Default maximum number of results returned by the
  /// [globalSearchRpcFunction] RPC.
  static const int globalSearchDefaultLimit = 20;

  /// Default result offset for the [globalSearchRpcFunction] RPC (zero-based).
  static const int globalSearchDefaultOffset = 0;

  // Column names
  static const String idColumn = 'id';
  static const String nameColumn = 'name';
  static const String projectIdColumn = 'project_id';

  /// The column holding a project contact's role.
  static const String roleColumn = 'role';

  /// The column holding a project contact's own words for an "other" role.
  static const String otherRoleColumn = 'other_role';

  /// The column holding a project contact's email address.
  static const String emailColumn = 'email';
  static const String userIdColumn = 'user_id';
  static const String creatorUserIdColumn = 'creator_user_id';
  static const String createdAtColumn = 'created_at';
  static const String estimateNameColumn = 'estimate_name';
  static const String updatedAtColumn = 'updated_at';
  static const String statusColumn = 'status';
  static const String isLockedColumn = 'is_locked';
  static const String detailLevelColumn = 'detail_level';
  static const String showMarkupColumn = 'show_markup';

  /// The name printed under Prepared for on the estimate.
  static const String preparedForNameColumn = 'prepared_for_name';

  /// Column of an estimate's own copy of the company name.
  static const String companyNameColumn = 'company_name';
  static const String lockedByUserIdColumn = 'locked_by_user_id';
  static const String lockedAtColumn = 'locked_at';
  static const String projectNameColumn = 'project_name';
  static const String descriptionColumn = 'description';
  static const String owningCompanyIdColumn = 'owning_company_id';
  static const String exportFolderLinkColumn = 'export_folder_link';
  static const String exportStorageProviderColumn = 'export_storage_provider';

  // Search history columns
  static const String searchTermColumn = 'search_term';
  static const String scopeColumn = 'scope';
  static const String searchCountColumn = 'search_count';
  static const String hasResultsColumn = 'has_results';

  /// Unique constraint columns for search_history upsert.
  /// Used with [SupabaseWrapper.upsert] onConflict parameter.
  static const String searchHistoryUpsertConflictColumns =
      '$userIdColumn,$searchTermColumn,$scopeColumn';

  /// Unique constraint columns for [projectSearchHistoryTable] upsert.
  /// Used with [SupabaseWrapper.upsert] onConflict parameter.
  static const String projectSearchHistoryUpsertConflictColumns =
      '$userIdColumn,$searchTermColumn';

  /// Maximum number of recent project-search entries returned by
  /// [ProjectSearchDataSource.getRecentProjectSearches]. Rows are bounded at
  /// the DB level via the `limit` parameter on [SupabaseWrapper.selectMatch].
  static const int recentProjectSearchesMaxResults = 50;

  // User profile columns (id field uses the shared idColumn above)
  static const String credentialIdColumn = 'credential_id';
  static const String firstNameColumn = 'first_name';
  static const String lastNameColumn = 'last_name';
  static const String professionalRoleColumn = 'professional_role';
  static const String profilePhotoUrlColumn = 'profile_photo_url';

  // Cost Estimation Logs columns
  static const String estimateIdColumn = 'estimate_id';
  static const String activityColumn = 'activity';
  static const String userColumn = 'user';
  static const String detailsColumn = 'details';
  static const String loggedAtColumn = 'logged_at';

  // Cost Items columns
  static const String itemTypeColumn = 'item_type';
  static const String itemTotalCostColumn = 'item_total_cost';
  static const String pricingMethodColumn = 'pricing_method';
  static const String dailyRateColumn = 'daily_rate';
  static const String jobAmountColumn = 'job_amount';

  // Your Rates columns (id and created_at/updated_at use the shared columns
  // above; companyIdColumn is the optional filter that actually scopes a
  // read to one company for a caller who belongs to more than one — see
  // YourRatesRepository's doc comment for why)
  static const String companyIdColumn = 'company_id';
  static const String categoryColumn = 'category';
  static const String itemNameColumn = 'item_name';
  static const String savedAtColumn = 'saved_at';
  static const String rateAmountColumn = 'rate_amount';
  static const String rateCurrencyColumn = 'rate_currency';
  static const String unitColumn = 'unit';
  static const String equipmentMethodColumn = 'equipment_method';
  static const String entryLabelColumn = 'entry_label';
  static const String lastUsedAtColumn = 'last_used_at';
  static const String refusedRowIdColumn = 'refused_row_id';
  static const String refusedAmountColumn = 'refused_amount';
  static const String acceptedAmountColumn = 'accepted_amount';
  static const String shownAtColumn = 'shown_at';
  static const String lineColumn = 'line';
  static const String reasonColumn = 'reason';
  static const String refusedAtColumn = 'refused_at';

  // Consent columns (id and user_id use the shared columns above; these
  // tables timestamp with published_at and recorded_at, not created_at)
  static const String consentTypeColumn = 'consent_type';
  static const String versionColumn = 'version';
  static const String documentUrlColumn = 'document_url';
  static const String publishedAtColumn = 'published_at';

  /// When a published version starts binding users.
  ///
  /// Distinct from [publishedAtColumn], which is audit metadata: a version can
  /// be inserted ahead of time and go live on schedule, and this is the column
  /// that decides whether it has. Read only on the local path, where the
  /// client resolves which version is in force; the remote path gets that
  /// answer from [currentConsentVersionsView] instead, so no DTO field holds
  /// it.
  static const String effectiveFromColumn = 'effective_from';
  static const String actionColumn = 'action';
  static const String recordedAtColumn = 'recorded_at';
  static const String appVersionColumn = 'app_version';
  static const String platformColumn = 'platform';

  /// The calculator's trade stores that follow the user's account: one row
  /// per entry the user added or changed, synced by the auto-subscribed
  /// `user_calculator_stores` stream (see `schema.dart`).
  static const String userCalculatorStoresTable = 'user_calculator_stores';

  /// Which trade store a row belongs to: a `calculator_store_kind_enum`
  /// label.
  static const String storeKindColumn = 'store_kind';

  /// The entry's fields as one JSON object, its keys owned by the app's row
  /// mapper.
  static const String valuesColumn = 'values';

  /// A cost line's breakdown as one JSON object, such as the unit price and
  /// the quantity.
  static const String calculationColumn = 'calculation';

  /// The unit system an entry was typed under: `imperial` or `metric`.
  static const String unitSystemColumn = 'unit_system';

  /// When an entry was deleted on a phone; `null` for a live row.
  static const String deletedAtColumn = 'deleted_at';

  /// The key inside `values` under which a changed default names the
  /// default it replaces; the server's one-live-row-per-default index reads
  /// it, so the upload connector knows it too.
  static const String seedKey = 'seed';

  /// Local-only PowerSync table of the remembered values the memory
  /// drawers offer back, one row per value.
  static const String calculatorRecentsTable = 'calculator_recents';

  /// The drawer a remembered value sits in: a function key id, or the
  /// shared angle drawer.
  static const String drawerColumn = 'drawer';

  /// A remembered value's place in its drawer, newest first from zero.
  static const String positionColumn = 'position';

  /// A remembered value's dimension: a `Dimension` name.
  static const String dimensionColumn = 'dimension';

  /// A remembered value's magnitude in its dimension's canonical unit.
  static const String magnitudeColumn = 'magnitude';

  /// Local-only PowerSync table of the calculator's history: one row per
  /// banked tape, what its history card shows.
  static const String calculatorSessionsTable = 'calculator_sessions';

  /// Local-only PowerSync table of the banked tapes themselves: one row
  /// per session, the chip list as JSON.
  static const String calculatorTapesTable = 'calculator_tapes';

  /// A session's name on its history card: the title the user gave at the
  /// bank or by a rename, `null` when none was given.
  static const String titleColumn = 'title';

  /// A session's last result as it read when banked; `null` for a tape
  /// banked without one.
  static const String resultTextColumn = 'result_text';

  /// A session's last result in its dimension's canonical unit.
  static const String resultValueColumn = 'result_value';

  /// A session's last result's dimension: a `Dimension` name.
  static const String resultDimensionColumn = 'result_dimension';

  /// The unit a session's last result was spelled in: a `Unit` name, or
  /// `null` for an angle or a bare number.
  static const String resultUnitColumn = 'result_unit';

  /// When a tape was last banked into its session.
  static const String lastCalculationAtColumn = 'last_calculation_at';

  /// The session a tape row belongs to.
  static const String sessionIdColumn = 'session_id';

  /// A tape's chip list as JSON text.
  static const String computationColumn = 'computation';

  /// The version of the JSON format a tape was written in.
  static const String schemaVersionColumn = 'schema_version';

  /// Local-only PowerSync table of the order of the function-key groups
  /// set in View all: one row per phone.
  static const String calculatorGroupOrderTable = 'calculator_group_order';

  /// The id of the one `calculator_group_order` row.
  static const String calculatorGroupOrderRowId = 'group_order';

  /// The five group ids in the user's order, as a JSON list.
  static const String groupOrderColumn = 'group_order';
}
