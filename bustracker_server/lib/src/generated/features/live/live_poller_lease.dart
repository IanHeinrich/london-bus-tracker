/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'dart:async' as _ida;
import 'package:serverpod/serverpod.dart' as _is;

/// Which server instance may poll a live feed, until when.
///
/// Renewed by the holder on every poll. Another instance takes it over only
/// once it has expired, so two instances never poll at once.
abstract class LivePollerLease
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
  LivePollerLease._({
    this.id,
    required this.name,
    required this.holder,
    required this.expiresAt,
  });

  factory LivePollerLease({
    int? id,
    required String name,
    required String holder,
    required DateTime expiresAt,
  }) = _LivePollerLeaseImpl;

  factory LivePollerLease.fromJson(Map<String, dynamic> jsonSerialization) {
    return LivePollerLease(
      id: jsonSerialization['id'] as int?,
      name: jsonSerialization['name'] as String,
      holder: jsonSerialization['holder'] as String,
      expiresAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['expiresAt'],
      ),
    );
  }

  static final t = LivePollerLeaseTable();

  static const db = LivePollerLeaseRepository._();

  @override
  int? id;

  /// What is being polled, e.g. `bods-vehicles`.
  String name;

  /// The instance holding the lease.
  String holder;

  DateTime expiresAt;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [LivePollerLease]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  LivePollerLease copyWith({
    int? id,
    String? name,
    String? holder,
    DateTime? expiresAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LivePollerLease',
      if (id != null) 'id': id,
      'name': name,
      'holder': holder,
      'expiresAt': expiresAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static LivePollerLeaseInclude include() {
    return LivePollerLeaseInclude._();
  }

  static LivePollerLeaseIncludeList includeList({
    _is.WhereExpressionBuilder<LivePollerLeaseTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<LivePollerLeaseTable>? orderBy,
    _is.OrderByListBuilder<LivePollerLeaseTable>? orderByList,
    LivePollerLeaseInclude? include,
  }) {
    return LivePollerLeaseIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(LivePollerLease.t),
      orderByList: orderByList?.call(LivePollerLease.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _LivePollerLeaseImpl extends LivePollerLease {
  _LivePollerLeaseImpl({
    int? id,
    required String name,
    required String holder,
    required DateTime expiresAt,
  }) : super._(
         id: id,
         name: name,
         holder: holder,
         expiresAt: expiresAt,
       );

  /// Returns a shallow copy of this [LivePollerLease]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  LivePollerLease copyWith({
    Object? id = _Undefined,
    String? name,
    String? holder,
    DateTime? expiresAt,
  }) {
    return LivePollerLease(
      id: id is int? ? id : this.id,
      name: name ?? this.name,
      holder: holder ?? this.holder,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }
}

class LivePollerLeaseUpdateTable extends _is.UpdateTable<LivePollerLeaseTable> {
  LivePollerLeaseUpdateTable(super.table);

  _is.ColumnValue<String, String> name(String value) => _is.ColumnValue(
    table.name,
    value,
  );

  _is.ColumnValue<String, String> holder(String value) => _is.ColumnValue(
    table.holder,
    value,
  );

  _is.ColumnValue<DateTime, DateTime> expiresAt(DateTime value) =>
      _is.ColumnValue(
        table.expiresAt,
        value,
      );
}

class LivePollerLeaseTable extends _is.Table<int?> {
  LivePollerLeaseTable({super.tableRelation})
    : super(tableName: 'live_poller_lease') {
    updateTable = LivePollerLeaseUpdateTable(this);
    name = _is.ColumnString(
      'name',
      this,
    );
    holder = _is.ColumnString(
      'holder',
      this,
    );
    expiresAt = _is.ColumnDateTime(
      'expiresAt',
      this,
    );
  }

  late final LivePollerLeaseUpdateTable updateTable;

  /// What is being polled, e.g. `bods-vehicles`.
  late final _is.ColumnString name;

  /// The instance holding the lease.
  late final _is.ColumnString holder;

  late final _is.ColumnDateTime expiresAt;

  @override
  List<_is.Column> get columns => [
    id,
    name,
    holder,
    expiresAt,
  ];
}

class LivePollerLeaseInclude extends _is.IncludeObject {
  LivePollerLeaseInclude._();

  @override
  Map<String, _is.Include?> get includes => {};

  @override
  _is.Table<int?> get table => LivePollerLease.t;
}

class LivePollerLeaseIncludeList extends _is.IncludeList {
  LivePollerLeaseIncludeList._({
    _is.WhereExpressionBuilder<LivePollerLeaseTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(LivePollerLease.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => LivePollerLease.t;
}

class LivePollerLeaseRepository {
  const LivePollerLeaseRepository._();

  /// Returns a list of [LivePollerLease]s matching the given query parameters.
  ///
  /// Use [where] to specify which items to include in the return value.
  /// If none is specified, all items will be returned.
  ///
  /// To specify the order of the items use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// The maximum number of items can be set by [limit]. If no limit is set,
  /// all items matching the query will be returned.
  ///
  /// [offset] defines how many items to skip, after which [limit] (or all)
  /// items are read from the database.
  ///
  /// ```dart
  /// var persons = await Persons.db.find(
  ///   session,
  ///   where: (t) => t.lastName.equals('Jones'),
  ///   orderBy: (t) => t.firstName,
  ///   limit: 100,
  /// );
  /// ```
  Future<List<LivePollerLease>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<LivePollerLeaseTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<LivePollerLeaseTable>? orderBy,
    _is.OrderByListBuilder<LivePollerLeaseTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<LivePollerLease>(
      where: where?.call(LivePollerLease.t),
      orderBy: orderBy?.call(LivePollerLease.t),
      orderByList: orderByList?.call(LivePollerLease.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [LivePollerLease]s matching the given query parameters every time the
  /// source tables are modified.
  ///
  /// Use [where] to specify which items to include in the return value.
  /// If none is specified, all items will be returned.
  ///
  /// To specify the order of the items use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// The maximum number of items can be set by [limit]. If no limit is set,
  /// all items matching the query will be returned.
  ///
  /// [offset] defines how many items to skip, after which [limit] (or all)
  /// items are read from the database.
  ///
  /// Use [throttle] to specify the minimum interval between queries. It can
  /// also be set to `null`, in which case the stream will only be throttled
  /// when its subscription is paused.
  ///
  /// Source tables are collected from the queried table, [where], [orderBy],
  /// [orderByList], and the [include] graph. [alsoTriggerOnTables] is added
  /// to that set. Pass [Table] instances such as `LivePollerLease.t`.
  ///
  /// Raw [Expression] SQL is not inspected. Tables referenced only in raw
  /// SQL must be passed via [alsoTriggerOnTables].
  ///
  /// The stream always reads committed state and never joins an ambient
  /// [Transaction]. Emissions for a write fire after that write commits.
  ///
  /// Currently only supported on SQLite. Calling this method on PostgreSQL
  /// throws an [UnsupportedError].
  ///
  /// ```dart
  /// var subscription = Persons.db.watch(
  ///   session,
  ///   where: (t) => t.lastName.equals('Jones'),
  ///   orderBy: (t) => t.firstName,
  ///   limit: 100,
  /// ).listen((persons) {
  ///   // Handle the latest matching rows.
  /// });
  /// ```
  _ida.Stream<List<LivePollerLease>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<LivePollerLeaseTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<LivePollerLeaseTable>? orderBy,
    _is.OrderByListBuilder<LivePollerLeaseTable>? orderByList,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<LivePollerLease>(
      where: where?.call(LivePollerLease.t),
      orderBy: orderBy?.call(LivePollerLease.t),
      orderByList: orderByList?.call(LivePollerLease.t),
      limit: limit,
      offset: offset,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [LivePollerLease] matching the given query parameters.
  ///
  /// Use [where] to specify which items to include in the return value.
  /// If none is specified, all items will be returned.
  ///
  /// To specify the order use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// [offset] defines how many items to skip, after which the next one will be picked.
  ///
  /// ```dart
  /// var youngestPerson = await Persons.db.findFirstRow(
  ///   session,
  ///   where: (t) => t.lastName.equals('Jones'),
  ///   orderBy: (t) => t.age,
  /// );
  /// ```
  Future<LivePollerLease?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<LivePollerLeaseTable>? where,
    int? offset,
    _is.OrderByBuilder<LivePollerLeaseTable>? orderBy,
    _is.OrderByListBuilder<LivePollerLeaseTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<LivePollerLease>(
      where: where?.call(LivePollerLease.t),
      orderBy: orderBy?.call(LivePollerLease.t),
      orderByList: orderByList?.call(LivePollerLease.t),
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [LivePollerLease] by its [id] or null if no such row exists.
  Future<LivePollerLease?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<LivePollerLease>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [LivePollerLease]s in the list and returns the inserted rows.
  ///
  /// The returned [LivePollerLease]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// insert, none of the rows will be inserted.
  ///
  /// If [ignoreConflicts] is set to `true`, rows that conflict with existing
  /// rows are silently skipped, and only the successfully inserted rows are
  /// returned.
  ///
  /// If [noReturn] is set to `true`, the inserted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<LivePollerLease>> insert(
    _is.DatabaseSession session,
    List<LivePollerLease> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<LivePollerLease>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [LivePollerLease] and returns the inserted row.
  ///
  /// The returned [LivePollerLease] will have its `id` field set.
  Future<LivePollerLease> insertRow(
    _is.DatabaseSession session,
    LivePollerLease row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<LivePollerLease>(
      row,
      transaction: transaction,
    );
  }

  /// Upserts all [LivePollerLease]s in the list and returns the resulting rows.
  ///
  /// If a row conflicts on the given [conflictColumns], the existing row is
  /// updated with the new values. Otherwise, a new row is inserted.
  ///
  /// If [updateColumns] is provided, only those columns will be updated on
  /// conflict. If null, all non-conflict, non-id columns are updated.
  ///
  /// If [updateWhere] is provided, the update only applies to rows matching the
  /// given expression. Conflicting rows that don't match are skipped and not
  /// returned, so the resulting list may be shorter than [rows].
  ///
  /// The returned [LivePollerLease]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<LivePollerLease>> upsert(
    _is.DatabaseSession session,
    List<LivePollerLease> rows, {
    required _is.ColumnSelections<LivePollerLeaseTable> conflictColumns,
    _is.ColumnSelections<LivePollerLeaseTable>? updateColumns,
    _is.WhereExpressionBuilder<LivePollerLeaseTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<LivePollerLease>(
      rows,
      conflictColumns: conflictColumns(LivePollerLease.t),
      updateColumns: updateColumns?.call(LivePollerLease.t),
      updateWhere: updateWhere?.call(LivePollerLease.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [LivePollerLease] and returns the resulting row.
  ///
  /// If the row conflicts on the given [conflictColumns], the existing row is
  /// updated. Otherwise, a new row is inserted.
  ///
  /// If [updateColumns] is provided, only those columns will be updated on
  /// conflict. If null, all non-conflict, non-id columns are updated.
  ///
  /// If [updateWhere] is provided, the update only applies when the existing
  /// row matches the expression. Returns `null` if no row was affected — for
  /// example when [updateWhere] does not match the conflicting row.
  ///
  /// The returned [LivePollerLease] will have its `id` field set.
  Future<LivePollerLease?> upsertRow(
    _is.DatabaseSession session,
    LivePollerLease row, {
    required _is.ColumnSelections<LivePollerLeaseTable> conflictColumns,
    _is.ColumnSelections<LivePollerLeaseTable>? updateColumns,
    _is.WhereExpressionBuilder<LivePollerLeaseTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<LivePollerLease>(
      row,
      conflictColumns: conflictColumns(LivePollerLease.t),
      updateColumns: updateColumns?.call(LivePollerLease.t),
      updateWhere: updateWhere?.call(LivePollerLease.t),
      transaction: transaction,
    );
  }

  /// Updates all [LivePollerLease]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<LivePollerLease>> update(
    _is.DatabaseSession session,
    List<LivePollerLease> rows, {
    _is.ColumnSelections<LivePollerLeaseTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<LivePollerLease>(
      rows,
      columns: columns?.call(LivePollerLease.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [LivePollerLease]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<LivePollerLease> updateRow(
    _is.DatabaseSession session,
    LivePollerLease row, {
    _is.ColumnSelections<LivePollerLeaseTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<LivePollerLease>(
      row,
      columns: columns?.call(LivePollerLease.t),
      transaction: transaction,
    );
  }

  /// Updates a single [LivePollerLease] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<LivePollerLease?> updateById(
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<LivePollerLeaseUpdateTable>
    columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<LivePollerLease>(
      id,
      columnValues: columnValues(LivePollerLease.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [LivePollerLease]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<LivePollerLease>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<LivePollerLeaseUpdateTable>
    columnValues,
    required _is.WhereExpressionBuilder<LivePollerLeaseTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<LivePollerLeaseTable>? orderBy,
    _is.OrderByListBuilder<LivePollerLeaseTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<LivePollerLease>(
      columnValues: columnValues(LivePollerLease.t.updateTable),
      where: where(LivePollerLease.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(LivePollerLease.t),
      orderByList: orderByList?.call(LivePollerLease.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [LivePollerLease]s in the list and returns the deleted rows.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<LivePollerLease>> delete(
    _is.DatabaseSession session,
    List<LivePollerLease> rows, {
    _is.OrderByBuilder<LivePollerLeaseTable>? orderBy,
    _is.OrderByListBuilder<LivePollerLeaseTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<LivePollerLease>(
      rows,
      orderBy: orderBy?.call(LivePollerLease.t),
      orderByList: orderByList?.call(LivePollerLease.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [LivePollerLease].
  Future<LivePollerLease> deleteRow(
    _is.DatabaseSession session,
    LivePollerLease row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<LivePollerLease>(
      row,
      transaction: transaction,
    );
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<LivePollerLease>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<LivePollerLeaseTable> where,
    _is.OrderByBuilder<LivePollerLeaseTable>? orderBy,
    _is.OrderByListBuilder<LivePollerLeaseTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<LivePollerLease>(
      where: where(LivePollerLease.t),
      orderBy: orderBy?.call(LivePollerLease.t),
      orderByList: orderByList?.call(LivePollerLease.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<LivePollerLeaseTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<LivePollerLease>(
      where: where?.call(LivePollerLease.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [LivePollerLease] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<LivePollerLeaseTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<LivePollerLease>(
      where: where(LivePollerLease.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
