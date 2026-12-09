import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/domain/study_invite.dart';
import 'package:studyu_designer_v2/domain/study_subject.dart';
import 'package:studyu_designer_v2/features/dashboard/studies_filter.dart';
import 'package:studyu_designer_v2/features/dashboard/studies_filter/filter_to_postgrest.dart';
import 'package:studyu_designer_v2/features/dashboard/studies_filter/filter_types.dart';
import 'package:studyu_designer_v2/features/study/realtime_study_design.dart';
import 'package:studyu_designer_v2/repositories/study_repository_interface.dart';
import 'package:studyu_designer_v2/repositories/supabase_client.dart';
import 'package:studyu_designer_v2/utils/debug_print.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

part 'api_client.g.dart';

abstract class StudyUApi() {
  Future<Study> saveStudy(Study study);

  Future<Study> fetchStudy(
    StudyID studyId, {
    bool withParticipantActivity = true,
    bool withInvites = false,
  });

  Future<List<Study>> getUserStudies({
    bool withParticipantActivity = false,
    bool forDashboardDisplay = false,
  });

  Future<StudiesPage> getUserStudiesPage({
    required int offset,
    required int limit,
    required StudiesTableColumn sortBy,
    required bool ascending,
    required StudiesFilter preset,
    required User currentUser,
    String? searchQuery,
    FilterGroup? advancedFilter,
    List<String> excludeIds,
  });

  Future<List<Study>> getPinnedUserStudies({required Set<String> pinnedIds});

  Future<void> deleteStudy(Study study);

  Future<StudyInvite> saveStudyInvite(StudyInvite invite);

  Future<StudyInvite> fetchStudyInvite(String code);

  Future<List<StudyInvite>> fetchStudyInvitesPage(
    StudyID studyId, {
    required int offset,
    required int limit,
    String? query,
    InviteCodesSortColumn sortBy = InviteCodesSortColumn.code,
    bool ascending = true,
  });

  Future<int> countStudyInvites(StudyID studyId, {String? query});

  Future<List<StudyInvite>> fetchDelegatedStudyInvitesPage(
    StudyID studyId, {
    required int offset,
    required int limit,
    required String? query,
    required InviteCodesSortColumn sortBy,
    required bool ascending,
  });

  Future<int> countDelegatedStudyInvites(StudyID studyId, {String? query});

  Future<StudyInvite> saveDelegatedStudyInvite(
    StudyInvite invite, {
    required bool editExisting,
  });

  Future<Study> fetchStudyFromInvite(String code);

  Future<void> deleteStudyInvite(StudyInvite invite);

  Future<void> deleteStudyInvites(StudyID studyId);

  Future<List<StudySubject>> deleteParticipants(
    Study study,
    List<StudySubject> participants,
  );

  /*
  Future<List<SubjectProgress>> deleteStudyProgress(
      Study study, List<SubjectProgress> records);
   */
  Future<AppConfig> fetchAppConfig();

  Future<StudyUUser> fetchUser(String userId);

  Future<StudyUUser> patchUserPreferences(
    String userId,
    Map<String, dynamic> patch,
  );

  Future<StudyFitbitCredentials> saveStudyFitbitCredentials(
    StudyFitbitCredentials credentials,
  );

  Future<StudyFitbitCredentials> fetchStudyFitbitCredentials(StudyID studyId);

  Future<void> deleteStudyFitbitCredentials(StudyFitbitCredentials credentials);
}

typedef SupabaseQueryExceptionHandler = void Function(SupabaseQueryError error);

/// Base class for domain-specific exceptions
class APIException() implements Exception;

class StudyNotFoundException() extends APIException;

class MeasurementNotFoundException() extends APIException;

class QuestionNotFoundException() extends APIException;

class ConsentItemNotFoundException() extends APIException;

class InterventionNotFoundException() extends APIException;

class InterventionTaskNotFoundException() extends APIException;

class ReportNotFoundException() extends APIException;

class ReportSectionNotFoundException() extends APIException;

class StudyInviteNotFoundException() extends APIException;

class UserNotFoundException() extends APIException;

abstract class PostgrestErrorCodes() {
  static const String isNotSingleItem = 'PGRST116';
}

class StudyUApiClient({
  /// Reference to the [SupabaseClient] injected via Riverpod
  @override required final SupabaseClient supabaseClient,
  final int testDelayMilliseconds = 0,
}) extends SupabaseClientDependant
    with SupabaseQueryMixin
    implements StudyUApi {
  static const studyInviteColumn = 'study_invite!study_invite_studyId_fkey(*)';

  static final studyColumns = [
    '*',
    'repo(*)',
    'study_fitbit_credentials!study_fitbit_credentials_studyId_fkey(*)',
    'study_participant_count',
    'study_ended_count',
    'active_subject_count',
    'study_missed_days',
  ];

  static final studyDisplayColumns = [
    'id',
    'title',
    'description',
    'user_id',
    'participation',
    'result_sharing',
    'status',
    'registry_published',
    'study_participant_count',
    'study_ended_count',
    'active_subject_count',
    'contact',
    'created_at',
    'membership_role',
    'manage_invites',
    'monitor_progress',
  ];

  static final studyWithParticipantActivityColumns = [
    ...studyColumns,
    'study_subject!study_subject_studyId_fkey(*)',
    'study_progress_export(*)',
  ];

  @override
  Future<List<StudySubject>> deleteParticipants(
    Study study,
    List<StudySubject> participants,
  ) async {
    await _testDelay();
    if (participants.isEmpty) {
      return await Future.value([]);
    }
    final selectionCriteria = participants.first.foreignKey(study);
    final request = deleteAll<StudySubject>(selectionCriteria);
    return await _awaitGuarded(request);
  }

  /*
  @override
  Future<List<SubjectProgress>> deleteStudyProgress(
      Study study, List<SubjectProgress> records) async {
    await _testDelay();
    if (records.isEmpty) {
      return Future.value([]);
    }
    final selectionCriteria = records
        .map((record) => {...record.primaryKeys, ...record.foreignKey(study)})
        .toList();
    final request = deleteAll<SubjectProgress>(selectionCriteria);
    return _awaitGuarded(request);
    return Future.value([]);
  }
   */

  /// This function fetches all studies for the current user.
  /// [withParticipantActivity] includes additional participant activity with all columns of Study table => [studyWithParticipantActivityColumns]
  /// [forDashboardDisplay] includes only columns required for the Dashboard page display => [studyDisplayColumns]
  /// otherwise, all columns are fetched => [studyColumns]
  ///
  ///
  /// @return List`<Study`>
  @override
  Future<List<Study>> getUserStudies({
    bool withParticipantActivity = false,
    bool forDashboardDisplay = true,
  }) async {
    await _testDelay();
    // TODO: fix Postgres policy for proper multi-tenancy
    final columns = withParticipantActivity
        ? studyWithParticipantActivityColumns
        : forDashboardDisplay
        ? studyDisplayColumns
        : studyColumns;
    if (forDashboardDisplay && !withParticipantActivity) {
      final rows = await supabaseClient
          .from('designer_study_cards')
          .select(columns.join(','));
      return deserializeList<Study>(rows);
    }
    final request = getAll<Study>(selectedColumns: columns);
    return await _awaitGuarded(request);
  }

  @override
  Future<StudiesPage> getUserStudiesPage({
    required int offset,
    required int limit,
    required StudiesTableColumn sortBy,
    required bool ascending,
    required StudiesFilter preset,
    required User currentUser,
    String? searchQuery,
    FilterGroup? advancedFilter,
    List<String> excludeIds = const [],
  }) async {
    await _testDelay();
    final sortColumn = _dbColumnForSort(sortBy);
    if (sortColumn == null) {
      throw ArgumentError(
        'Column ${sortBy.name} cannot be used for server-side sorting',
      );
    }

    try {
      var q = supabaseClient
          .from('designer_study_cards')
          .select(studyDisplayColumns.join(','));

      q = _applyPresetFilter(q, preset, currentUser);

      final trimmed = searchQuery?.trim() ?? '';
      if (trimmed.isNotEmpty) {
        final escaped = escapePostgrestLikeLiteral(trimmed);
        q = q.ilike('title', '%$escaped%');
      }

      if (advancedFilter != null) {
        final expr = buildPostgrestFilterExpression(
          advancedFilter,
          currentUser,
        );
        if (expr != null && expr.isNotEmpty) {
          q = q.or(expr);
        }
      }

      if (excludeIds.isNotEmpty) {
        q = q.not('id', 'in', '(${excludeIds.join(',')})');
      }

      final response = await q
          .order(sortColumn, ascending: ascending)
          .order('id', ascending: true) // stable tiebreaker
          .range(offset, offset + limit - 1)
          .count(CountOption.exact);

      return StudiesPage(
        studies: deserializeList<Study>(response.data),
        totalCount: response.count,
      );
    } on UnsupportedFilterException {
      rethrow;
    } on PostgrestException catch (error) {
      throw _apiException(
        error: SupabaseQueryError(
          statusCode: error.code,
          message: error.message,
          details: error.details,
        ),
      );
    } catch (e) {
      throw _apiException(error: e);
    }
  }

  @override
  Future<List<Study>> getPinnedUserStudies({
    required Set<String> pinnedIds,
  }) async {
    if (pinnedIds.isEmpty) return [];
    await _testDelay();
    try {
      final data = await supabaseClient
          .from('designer_study_cards')
          .select(studyDisplayColumns.join(','))
          .inFilter('id', pinnedIds.toList());
      return deserializeList<Study>(data);
    } on PostgrestException catch (error) {
      throw _apiException(
        error: SupabaseQueryError(
          statusCode: error.code,
          message: error.message,
          details: error.details,
        ),
      );
    } catch (e) {
      throw _apiException(error: e);
    }
  }

  PostgrestFilterBuilder<List<Map<String, dynamic>>> _applyPresetFilter(
    PostgrestFilterBuilder<List<Map<String, dynamic>>> q,
    StudiesFilter preset,
    User currentUser,
  ) {
    switch (preset) {
      case StudiesFilter.owned:
        return q.eq('user_id', currentUser.id);
      case StudiesFilter.shared:
        return q.not('membership_role', 'is', null);
      case StudiesFilter.public:
        return q.or('registry_published.eq.true,result_sharing.eq.public');
      case StudiesFilter.all:
        return q;
    }
  }

  static String? _dbColumnForSort(StudiesTableColumn column) {
    switch (column) {
      case StudiesTableColumn.title:
        return 'title';
      case StudiesTableColumn.status:
        return 'status';
      case StudiesTableColumn.participation:
        return 'participation';
      case StudiesTableColumn.createdAt:
        return 'created_at';
      case StudiesTableColumn.enrolled:
        return 'study_participant_count';
      case StudiesTableColumn.active:
        return 'active_subject_count';
      case StudiesTableColumn.completed:
        return 'study_ended_count';
      case StudiesTableColumn.pin:
      case StudiesTableColumn.action:
        return null;
    }
  }

  @override
  Future<Study> fetchStudy(
    StudyID studyId, {
    bool withParticipantActivity = true,
    bool withInvites = false,
  }) async {
    await _testDelay();
    final sharedDesign = await supabaseClient.rpc<Map<String, dynamic>?>(
      'get_shared_study_design',
      params: {'study_uuid': studyId},
    );
    if (sharedDesign != null) {
      return studyWithRawDesign(Study.fromJson(sharedDesign), sharedDesign);
    }

    final columns = [
      ...(withParticipantActivity
          ? studyWithParticipantActivityColumns
          : studyColumns),
      if (withInvites) studyInviteColumn,
    ];
    final request = supabaseClient
        .from(Study.tableName)
        .select(columns.join(','))
        .eq('id', studyId)
        .single()
        .then((json) => studyWithRawDesign(Study.fromJson(json), json))
        .onError<PostgrestException>((error, stackTrace) {
          throw SupabaseQueryError(
            statusCode: error.code,
            message: error.message,
            details: error.details,
          );
        });
    return await _awaitGuarded(
      request,
      onError: {
        PostgrestErrorCodes.isNotSingleItem: (e) =>
            throw StudyNotFoundException(),
      },
    );
  }

  @override
  Future<void> deleteStudy(Study study) async {
    await _testDelay();
    await study.delete();
  }

  @override
  Future<Study> saveStudy(Study study) async {
    await _testDelay();
    if (study.userId != supabaseClient.auth.currentUser?.id) {
      final design = await supabaseClient.rpc<Map<String, dynamic>>(
        'save_shared_study_design',
        params: {'study_uuid': study.id, 'design': study.toJson()},
      );
      return Study.fromJson(design);
    }
    // Chain a fetch request to make sure we return a complete and updated study
    final request = study.save().then((study) => fetchStudy(study.id));
    return await _awaitGuarded<Study>(request);
  }

  @override
  Future<StudyInvite> fetchStudyInvite(String code) async {
    final cleanCode = code.trim().toLowerCase();
    await _testDelay();
    final request = getByColumn<StudyInvite>('code', cleanCode);
    return await _awaitGuarded(
      request,
      onError: {
        PostgrestErrorCodes.isNotSingleItem: (e) =>
            throw StudyInviteNotFoundException(),
      },
    );
  }

  @override
  Future<List<StudyInvite>> fetchStudyInvitesPage(
    StudyID studyId, {
    required int offset,
    required int limit,
    String? query,
    InviteCodesSortColumn sortBy = InviteCodesSortColumn.code,
    bool ascending = true,
  }) async {
    await _testDelay();
    final request = _applyInviteCodeQuery(
      supabaseClient
          .from(StudyInvite.tableName)
          .select('*,study_invite_participant_count'),
      studyId: studyId,
      query: query,
    );
    final response = await _awaitGuarded(
      _applyInviteCodeSorting(
        request,
        sortBy: sortBy,
        ascending: ascending,
      ).range(offset, offset + limit - 1),
    );
    return deserializeList<StudyInvite>(response);
  }

  @override
  Future<int> countStudyInvites(StudyID studyId, {String? query}) async {
    await _testDelay();
    return await _awaitGuarded(
      _applyInviteCodeQuery(
        supabaseClient.from(StudyInvite.tableName).count(),
        studyId: studyId,
        query: query,
      ),
    );
  }

  @override
  Future<List<StudyInvite>> fetchDelegatedStudyInvitesPage(
    StudyID studyId, {
    required int offset,
    required int limit,
    required String? query,
    required InviteCodesSortColumn sortBy,
    required bool ascending,
  }) async {
    final rows = await _awaitGuarded(
      supabaseClient.rpc<List<dynamic>>(
        'list_delegated_study_invites',
        params: {
          'study_uuid': studyId,
          'page_offset': offset,
          'page_size': limit,
          'search_query': ?query,
          'sort_by_enrolled': sortBy == InviteCodesSortColumn.enrolled,
          'ascending': ascending,
        },
      ),
    );
    return [
      for (final row in rows.cast<Map<String, dynamic>>())
        StudyInvite.fromJson({...row, 'study_id': studyId}),
    ];
  }

  @override
  Future<int> countDelegatedStudyInvites(StudyID studyId, {String? query}) =>
      _awaitGuarded(
        supabaseClient.rpc<int>(
          'count_delegated_study_invites',
          params: {'study_uuid': studyId, 'search_query': ?query},
        ),
      );

  @override
  Future<StudyInvite> saveDelegatedStudyInvite(
    StudyInvite invite, {
    required bool editExisting,
  }) async {
    final code = await _awaitGuarded(
      supabaseClient.rpc<String>(
        'save_delegated_study_invite',
        params: {
          'study_uuid': invite.studyId,
          'requested_code': invite.code,
          'intervention_ids': ?invite.preselectedInterventionIds,
          'edit_existing': editExisting,
        },
      ),
    );
    return StudyInvite(
      code,
      invite.studyId,
      preselectedInterventionIds: invite.preselectedInterventionIds,
      participantCount: invite.participantCount,
    );
  }

  @override
  Future<Study> fetchStudyFromInvite(String code) async {
    final cleanCode = code.trim().toLowerCase();
    await _testDelay();
    try {
      final request = await executeRpc(
        'get_study_record_from_invite',
        params: {'invite_code': cleanCode},
      );
      return deserializeObject<Study>(request);
    } catch (e) {
      throw StudyInviteNotFoundException();
    }
  }

  String? _trimmedOrNull(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  PostgrestTransformBuilder<PostgrestList> _applyInviteCodeSorting(
    PostgrestTransformBuilder<PostgrestList> request, {
    required InviteCodesSortColumn sortBy,
    required bool ascending,
  }) {
    return switch (sortBy) {
      InviteCodesSortColumn.code => request.order('code', ascending: ascending),
      InviteCodesSortColumn.enrolled =>
        request
            .order('study_invite_participant_count', ascending: ascending)
            .order('code', ascending: true),
    };
  }

  PostgrestFilterBuilder<T> _applyInviteCodeQuery<T>(
    PostgrestFilterBuilder<T> request, {
    required StudyID studyId,
    required String? query,
  }) {
    PostgrestFilterBuilder<T> filtered = request.eq('study_id', studyId);

    final trimmedQuery = _trimmedOrNull(query);
    if (trimmedQuery != null) {
      filtered = filtered.ilike('code', '%$trimmedQuery%');
    }

    return filtered;
  }

  @override
  Future<StudyInvite> saveStudyInvite(StudyInvite invite) async {
    await _testDelay();
    final request = invite.save(); // upsert will override existing record
    return await _awaitGuarded<StudyInvite>(request);
  }

  @override
  Future<void> deleteStudyInvite(StudyInvite invite) =>
      _revokeStudyInvites(invite.studyId, code: invite.code);

  @override
  Future<void> deleteStudyInvites(StudyID studyId) =>
      _revokeStudyInvites(studyId);

  Future<void> _revokeStudyInvites(StudyID studyId, {String? code}) async {
    await _testDelay();
    await _awaitGuarded(
      executeRpc(
        'revoke_delegated_study_invite',
        params: {'study_uuid': studyId, 'invite_code': ?code},
      ),
    );
  }

  @override
  Future<AppConfig> fetchAppConfig() {
    final request = AppConfig.getAppConfig();
    return _awaitGuarded(request);
  }

  @override
  Future<StudyUUser> fetchUser(String userId) async {
    await _testDelay();
    final request = getById<StudyUUser>(userId);
    return await _awaitGuarded(
      request,
      onError: {
        PostgrestErrorCodes.isNotSingleItem: (e) =>
            throw UserNotFoundException(),
      },
    );
  }

  @override
  Future<StudyUUser> patchUserPreferences(
    String userId,
    Map<String, dynamic> patch,
  ) async {
    await _testDelay();
    final request = StudyUUser.patchPreferences(userId, patch);
    return await _awaitGuarded<StudyUUser>(request);
  }

  @override
  Future<StudyFitbitCredentials> saveStudyFitbitCredentials(
    StudyFitbitCredentials credentials,
  ) async {
    await _testDelay();
    final request = credentials.save();
    return await _awaitGuarded<StudyFitbitCredentials>(request);
  }

  @override
  Future<StudyFitbitCredentials> fetchStudyFitbitCredentials(
    StudyID studyId,
  ) async {
    await _testDelay();
    final request = getById<StudyFitbitCredentials>(studyId);
    return await _awaitGuarded(
      request,
      onError: {
        PostgrestErrorCodes.isNotSingleItem: (e) =>
            throw StudyNotFoundException(),
      },
    );
  }

  @override
  Future<void> deleteStudyFitbitCredentials(
    StudyFitbitCredentials credentials,
  ) async {
    await _testDelay();
    final request = credentials.delete();
    return await _awaitGuarded<void>(request);
  }

  /// Helper that tries to complete the given Supabase query [future] while
  /// dispatching errors to the registered [onError] handlers.
  ///
  /// [onError] handlers may resolve the error directly or re-raise a
  /// domain-specific exception that bubbles up to the data layer.
  ///
  /// Raises a generic [APIException] for errors that cannot be handled.
  Future<T> _awaitGuarded<T>(
    Future<T> future, {
    Map<String, SupabaseQueryExceptionHandler>? onError,
  }) async {
    try {
      final result = await future;
      return result;
    } on SupabaseQueryError catch (e) {
      if (onError == null ||
          onError[e.statusCode] == null ||
          e.statusCode == null) {
        throw _apiException(error: e);
      }
      final errorHandler = onError[e.statusCode]!;
      errorHandler(e);
    } catch (e) {
      throw _apiException(error: e);
    }
    throw _apiException();
  }

  APIException _apiException({Object? error}) {
    if (error != null && error is SupabaseQueryError) {
      debugLog("Supabase Exception encountered");
      debugLog(error.statusCode.toString());
      debugLog(error.details.toString());
      debugLog(error.message);
    } else if (error != null) {
      debugLog("Unknown exception encountered");
      debugLog(error.toString());
    } else {
      debugLog("Unknown exception encountered. No error provided.");
    }
    return APIException();
  }

  Future<void> _testDelay() async {
    await Future.delayed(
      Duration(milliseconds: testDelayMilliseconds),
      () => null,
    );
  }
}

@riverpod
StudyUApiClient apiClient(Ref ref) =>
    StudyUApiClient(supabaseClient: ref.watch(supabaseClientProvider));
