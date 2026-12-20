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

/// One bus stop, shared by every line that calls at it.
abstract class BusStop
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
  BusStop._({
    this.id,
    required this.naptanId,
    required this.name,
    this.stopLetter,
    this.towards,
    required this.lat,
    required this.lon,
    required this.updatedAt,
  });

  factory BusStop({
    int? id,
    required String naptanId,
    required String name,
    String? stopLetter,
    String? towards,
    required double lat,
    required double lon,
    required DateTime updatedAt,
  }) = _BusStopImpl;

  factory BusStop.fromJson(Map<String, dynamic> jsonSerialization) {
    return BusStop(
      id: jsonSerialization['id'] as int?,
      naptanId: jsonSerialization['naptanId'] as String,
      name: jsonSerialization['name'] as String,
      stopLetter: jsonSerialization['stopLetter'] as String?,
      towards: jsonSerialization['towards'] as String?,
      lat: (jsonSerialization['lat'] as num).toDouble(),
      lon: (jsonSerialization['lon'] as num).toDouble(),
      updatedAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['updatedAt'],
      ),
    );
  }

  static final t = BusStopTable();

  static const db = BusStopRepository._();

  @override
  int? id;

  /// The NaPTAN ATCO code, e.g. `490000235V`. Matches BODS `DestinationRef`.
  String naptanId;

  String name;

  /// The letter on the stop flag, e.g. `V`, when it has one.
  String? stopLetter;

  /// TfL's "towards" text for the flag, when it has one.
  String? towards;

  double lat;

  double lon;

  /// When the row last changed. A refresh that finds nothing new leaves it.
  DateTime updatedAt;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [BusStop]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  BusStop copyWith({
    int? id,
    String? naptanId,
    String? name,
    String? stopLetter,
    String? towards,
    double? lat,
    double? lon,
    DateTime? updatedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'BusStop',
      if (id != null) 'id': id,
      'naptanId': naptanId,
      'name': name,
      if (stopLetter != null) 'stopLetter': stopLetter,
      if (towards != null) 'towards': towards,
      'lat': lat,
      'lon': lon,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'BusStop',
      if (id != null) 'id': id,
      'naptanId': naptanId,
      'name': name,
      if (stopLetter != null) 'stopLetter': stopLetter,
      if (towards != null) 'towards': towards,
      'lat': lat,
      'lon': lon,
      'updatedAt': updatedAt.toJson(),
    };
  }

  static BusStopInclude include() {
    return BusStopInclude._();
  }

  static BusStopIncludeList includeList({
    _is.WhereExpressionBuilder<BusStopTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<BusStopTable>? orderBy,
    _is.OrderByListBuilder<BusStopTable>? orderByList,
    BusStopInclude? include,
  }) {
    return BusStopIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(BusStop.t),
      orderByList: orderByList?.call(BusStop.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _BusStopImpl extends BusStop {
  _BusStopImpl({
    int? id,
    required String naptanId,
    required String name,
    String? stopLetter,
    String? towards,
    required double lat,
    required double lon,
    required DateTime updatedAt,
  }) : super._(
         id: id,
         naptanId: naptanId,
         name: name,
         stopLetter: stopLetter,
         towards: towards,
         lat: lat,
         lon: lon,
         updatedAt: updatedAt,
       );

  /// Returns a shallow copy of this [BusStop]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  BusStop copyWith({
    Object? id = _Undefined,
    String? naptanId,
    String? name,
    Object? stopLetter = _Undefined,
    Object? towards = _Undefined,
    double? lat,
    double? lon,
    DateTime? updatedAt,
  }) {
    return BusStop(
      id: id is int? ? id : this.id,
      naptanId: naptanId ?? this.naptanId,
      name: name ?? this.name,
      stopLetter: stopLetter is String? ? stopLetter : this.stopLetter,
      towards: towards is String? ? towards : this.towards,
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class BusStopUpdateTable extends _is.UpdateTable<BusStopTable> {
  BusStopUpdateTable(super.table);

  _is.ColumnValue<String, String> naptanId(String value) => _is.ColumnValue(
    table.naptanId,
    value,
  );

  _is.ColumnValue<String, String> name(String value) => _is.ColumnValue(
    table.name,
    value,
  );

  _is.ColumnValue<String, String> stopLetter(String? value) => _is.ColumnValue(
    table.stopLetter,
    value,
  );

  _is.ColumnValue<String, String> towards(String? value) => _is.ColumnValue(
    table.towards,
    value,
  );

  _is.ColumnValue<double, double> lat(double value) => _is.ColumnValue(
    table.lat,
    value,
  );

  _is.ColumnValue<double, double> lon(double value) => _is.ColumnValue(
    table.lon,
    value,
  );

  _is.ColumnValue<DateTime, DateTime> updatedAt(DateTime value) =>
      _is.ColumnValue(
        table.updatedAt,
        value,
      );
}

class BusStopTable extends _is.Table<int?> {
  BusStopTable({super.tableRelation}) : super(tableName: 'bus_stop') {
    updateTable = BusStopUpdateTable(this);
    naptanId = _is.ColumnString(
      'naptanId',
      this,
    );
    name = _is.ColumnString(
      'name',
      this,
    );
    stopLetter = _is.ColumnString(
      'stopLetter',
      this,
    );
    towards = _is.ColumnString(
      'towards',
      this,
    );
    lat = _is.ColumnDouble(
      'lat',
      this,
    );
    lon = _is.ColumnDouble(
      'lon',
      this,
    );
    updatedAt = _is.ColumnDateTime(
      'updatedAt',
      this,
    );
  }

  late final BusStopUpdateTable updateTable;

  /// The NaPTAN ATCO code, e.g. `490000235V`. Matches BODS `DestinationRef`.
  late final _is.ColumnString naptanId;

  late final _is.ColumnString name;

  /// The letter on the stop flag, e.g. `V`, when it has one.
  late final _is.ColumnString stopLetter;

  /// TfL's "towards" text for the flag, when it has one.
  late final _is.ColumnString towards;

  late final _is.ColumnDouble lat;

  late final _is.ColumnDouble lon;

  /// When the row last changed. A refresh that finds nothing new leaves it.
  late final _is.ColumnDateTime updatedAt;

  @override
  List<_is.Column> get columns => [
    id,
    naptanId,
    name,
    stopLetter,
    towards,
    lat,
    lon,
    updatedAt,
  ];
}

class BusStopInclude extends _is.IncludeObject {
  BusStopInclude._();

  @override
  Map<String, _is.Include?> get includes => {};

  @override
  _is.Table<int?> get table => BusStop.t;
}

class BusStopIncludeList extends _is.IncludeList {
  BusStopIncludeList._({
    _is.WhereExpressionBuilder<BusStopTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(BusStop.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => BusStop.t;
}

class BusStopRepository {
  const BusStopRepository._();

  /// Returns a list of [BusStop]s matching the given query parameters.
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
  Future<List<BusStop>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<BusStopTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<BusStopTable>? orderBy,
    _is.OrderByListBuilder<BusStopTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<BusStop>(
      where: where?.call(BusStop.t),
      orderBy: orderBy?.call(BusStop.t),
      orderByList: orderByList?.call(BusStop.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [BusStop]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `BusStop.t`.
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
  _ida.Stream<List<BusStop>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<BusStopTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<BusStopTable>? orderBy,
    _is.OrderByListBuilder<BusStopTable>? orderByList,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<BusStop>(
      where: where?.call(BusStop.t),
      orderBy: orderBy?.call(BusStop.t),
      orderByList: orderByList?.call(BusStop.t),
      limit: limit,
      offset: offset,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [BusStop] matching the given query parameters.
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
  Future<BusStop?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<BusStopTable>? where,
    int? offset,
    _is.OrderByBuilder<BusStopTable>? orderBy,
    _is.OrderByListBuilder<BusStopTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<BusStop>(
      where: where?.call(BusStop.t),
      orderBy: orderBy?.call(BusStop.t),
      orderByList: orderByList?.call(BusStop.t),
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [BusStop] by its [id] or null if no such row exists.
  Future<BusStop?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<BusStop>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [BusStop]s in the list and returns the inserted rows.
  ///
  /// The returned [BusStop]s will have their `id` fields set.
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
  Future<List<BusStop>> insert(
    _is.DatabaseSession session,
    List<BusStop> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<BusStop>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [BusStop] and returns the inserted row.
  ///
  /// The returned [BusStop] will have its `id` field set.
  Future<BusStop> insertRow(
    _is.DatabaseSession session,
    BusStop row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<BusStop>(
      row,
      transaction: transaction,
    );
  }

  /// Upserts all [BusStop]s in the list and returns the resulting rows.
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
  /// The returned [BusStop]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<BusStop>> upsert(
    _is.DatabaseSession session,
    List<BusStop> rows, {
    required _is.ColumnSelections<BusStopTable> conflictColumns,
    _is.ColumnSelections<BusStopTable>? updateColumns,
    _is.WhereExpressionBuilder<BusStopTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<BusStop>(
      rows,
      conflictColumns: conflictColumns(BusStop.t),
      updateColumns: updateColumns?.call(BusStop.t),
      updateWhere: updateWhere?.call(BusStop.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [BusStop] and returns the resulting row.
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
  /// The returned [BusStop] will have its `id` field set.
  Future<BusStop?> upsertRow(
    _is.DatabaseSession session,
    BusStop row, {
    required _is.ColumnSelections<BusStopTable> conflictColumns,
    _is.ColumnSelections<BusStopTable>? updateColumns,
    _is.WhereExpressionBuilder<BusStopTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<BusStop>(
      row,
      conflictColumns: conflictColumns(BusStop.t),
      updateColumns: updateColumns?.call(BusStop.t),
      updateWhere: updateWhere?.call(BusStop.t),
      transaction: transaction,
    );
  }

  /// Updates all [BusStop]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<BusStop>> update(
    _is.DatabaseSession session,
    List<BusStop> rows, {
    _is.ColumnSelections<BusStopTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<BusStop>(
      rows,
      columns: columns?.call(BusStop.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [BusStop]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<BusStop> updateRow(
    _is.DatabaseSession session,
    BusStop row, {
    _is.ColumnSelections<BusStopTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<BusStop>(
      row,
      columns: columns?.call(BusStop.t),
      transaction: transaction,
    );
  }

  /// Updates a single [BusStop] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<BusStop?> updateById(
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<BusStopUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<BusStop>(
      id,
      columnValues: columnValues(BusStop.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [BusStop]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<BusStop>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<BusStopUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<BusStopTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<BusStopTable>? orderBy,
    _is.OrderByListBuilder<BusStopTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<BusStop>(
      columnValues: columnValues(BusStop.t.updateTable),
      where: where(BusStop.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(BusStop.t),
      orderByList: orderByList?.call(BusStop.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [BusStop]s in the list and returns the deleted rows.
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
  Future<List<BusStop>> delete(
    _is.DatabaseSession session,
    List<BusStop> rows, {
    _is.OrderByBuilder<BusStopTable>? orderBy,
    _is.OrderByListBuilder<BusStopTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<BusStop>(
      rows,
      orderBy: orderBy?.call(BusStop.t),
      orderByList: orderByList?.call(BusStop.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [BusStop].
  Future<BusStop> deleteRow(
    _is.DatabaseSession session,
    BusStop row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<BusStop>(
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
  Future<List<BusStop>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<BusStopTable> where,
    _is.OrderByBuilder<BusStopTable>? orderBy,
    _is.OrderByListBuilder<BusStopTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<BusStop>(
      where: where(BusStop.t),
      orderBy: orderBy?.call(BusStop.t),
      orderByList: orderByList?.call(BusStop.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<BusStopTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<BusStop>(
      where: where?.call(BusStop.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [BusStop] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<BusStopTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<BusStop>(
      where: where(BusStop.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
