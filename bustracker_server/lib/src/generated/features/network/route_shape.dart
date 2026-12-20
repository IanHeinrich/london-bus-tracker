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
import 'package:bustracker_server/src/generated/protocol.dart' as _ixvr0t0u;
import 'package:serverpod/serverpod.dart' as _is;
import '../../features/network/route_direction.dart' as _ig4oj39u;

/// The drawn line and ordered stops of one line in one direction.
///
/// For a branching route this holds the longest branch only.
abstract class RouteShape
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
  RouteShape._({
    this.id,
    required this.lineId,
    required this.direction,
    required this.points,
    required this.stopNaptanIds,
    required this.version,
    required this.updatedAt,
    this.terminusNaptanIds,
  });

  factory RouteShape({
    int? id,
    required String lineId,
    required _ig4oj39u.RouteDirection direction,
    required List<double> points,
    required List<String> stopNaptanIds,
    required String version,
    required DateTime updatedAt,
    List<String>? terminusNaptanIds,
  }) = _RouteShapeImpl;

  factory RouteShape.fromJson(Map<String, dynamic> jsonSerialization) {
    return RouteShape(
      id: jsonSerialization['id'] as int?,
      lineId: jsonSerialization['lineId'] as String,
      direction: _ig4oj39u.RouteDirection.fromJson(
        (jsonSerialization['direction'] as String),
      ),
      points: _ixvr0t0u.Protocol().deserialize<List<double>>(
        jsonSerialization['points'],
      ),
      stopNaptanIds: _ixvr0t0u.Protocol().deserialize<List<String>>(
        jsonSerialization['stopNaptanIds'],
      ),
      version: jsonSerialization['version'] as String,
      updatedAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['updatedAt'],
      ),
      terminusNaptanIds: jsonSerialization['terminusNaptanIds'] == null
          ? null
          : _ixvr0t0u.Protocol().deserialize<List<String>>(
              jsonSerialization['terminusNaptanIds'],
            ),
    );
  }

  static final t = RouteShapeTable();

  static const db = RouteShapeRepository._();

  @override
  int? id;

  String lineId;

  _ig4oj39u.RouteDirection direction;

  /// The polyline flattened as [lat, lon, lat, lon, ...], in travel order.
  List<double> points;

  /// NaPTAN ids of the stops in calling order.
  List<String> stopNaptanIds;

  /// A hash of [points] and [stopNaptanIds]. The app caches a shape by it
  /// and sends it back as `knownVersion`.
  String version;

  /// When the shape last changed. A refresh that finds nothing new leaves it.
  DateTime updatedAt;

  /// NaPTAN ids of the last stop of each of the line's scheduled (`Regular`)
  /// routes in this direction, the stored branch's included. A bus whose
  /// trip ends at one runs a timetabled short route, so is not ending early.
  /// Not part of [version], so filling it leaves the app's cached copy
  /// current. Null on a row no refresh has filled since the field was added.
  List<String>? terminusNaptanIds;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [RouteShape]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  RouteShape copyWith({
    int? id,
    String? lineId,
    _ig4oj39u.RouteDirection? direction,
    List<double>? points,
    List<String>? stopNaptanIds,
    String? version,
    DateTime? updatedAt,
    List<String>? terminusNaptanIds = const _is.$UndefinedList<String>(),
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'RouteShape',
      if (id != null) 'id': id,
      'lineId': lineId,
      'direction': direction.toJson(),
      'points': points.toJson(),
      'stopNaptanIds': stopNaptanIds.toJson(),
      'version': version,
      'updatedAt': updatedAt.toJson(),
      if (terminusNaptanIds != null)
        'terminusNaptanIds': terminusNaptanIds?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'RouteShape',
      if (id != null) 'id': id,
      'lineId': lineId,
      'direction': direction.toJson(),
      'points': points.toJson(),
      'stopNaptanIds': stopNaptanIds.toJson(),
      'version': version,
      'updatedAt': updatedAt.toJson(),
    };
  }

  static RouteShapeInclude include() {
    return RouteShapeInclude._();
  }

  static RouteShapeIncludeList includeList({
    _is.WhereExpressionBuilder<RouteShapeTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<RouteShapeTable>? orderBy,
    _is.OrderByListBuilder<RouteShapeTable>? orderByList,
    RouteShapeInclude? include,
  }) {
    return RouteShapeIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(RouteShape.t),
      orderByList: orderByList?.call(RouteShape.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _RouteShapeImpl extends RouteShape {
  _RouteShapeImpl({
    int? id,
    required String lineId,
    required _ig4oj39u.RouteDirection direction,
    required List<double> points,
    required List<String> stopNaptanIds,
    required String version,
    required DateTime updatedAt,
    List<String>? terminusNaptanIds,
  }) : super._(
         id: id,
         lineId: lineId,
         direction: direction,
         points: points,
         stopNaptanIds: stopNaptanIds,
         version: version,
         updatedAt: updatedAt,
         terminusNaptanIds: terminusNaptanIds,
       );

  /// Returns a shallow copy of this [RouteShape]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  RouteShape copyWith({
    Object? id = _Undefined,
    String? lineId,
    _ig4oj39u.RouteDirection? direction,
    List<double>? points,
    List<String>? stopNaptanIds,
    String? version,
    DateTime? updatedAt,
    List<String>? terminusNaptanIds = const _is.$UndefinedList<String>(),
  }) {
    return RouteShape(
      id: id is int? ? id : this.id,
      lineId: lineId ?? this.lineId,
      direction: direction ?? this.direction,
      points: points ?? this.points.map((e0) => e0).toList(),
      stopNaptanIds:
          stopNaptanIds ?? this.stopNaptanIds.map((e0) => e0).toList(),
      version: version ?? this.version,
      updatedAt: updatedAt ?? this.updatedAt,
      terminusNaptanIds: terminusNaptanIds is _is.UndefinedSentinel
          ? this.terminusNaptanIds?.map((e0) => e0).toList()
          : terminusNaptanIds,
    );
  }
}

class RouteShapeUpdateTable extends _is.UpdateTable<RouteShapeTable> {
  RouteShapeUpdateTable(super.table);

  _is.ColumnValue<String, String> lineId(String value) => _is.ColumnValue(
    table.lineId,
    value,
  );

  _is.ColumnValue<_ig4oj39u.RouteDirection, _ig4oj39u.RouteDirection> direction(
    _ig4oj39u.RouteDirection value,
  ) => _is.ColumnValue(
    table.direction,
    value,
  );

  _is.ColumnValue<List<double>, List<double>> points(List<double> value) =>
      _is.ColumnValue(
        table.points,
        value,
      );

  _is.ColumnValue<List<String>, List<String>> stopNaptanIds(
    List<String> value,
  ) => _is.ColumnValue(
    table.stopNaptanIds,
    value,
  );

  _is.ColumnValue<String, String> version(String value) => _is.ColumnValue(
    table.version,
    value,
  );

  _is.ColumnValue<DateTime, DateTime> updatedAt(DateTime value) =>
      _is.ColumnValue(
        table.updatedAt,
        value,
      );

  _is.ColumnValue<List<String>, List<String>> terminusNaptanIds(
    List<String>? value,
  ) => _is.ColumnValue(
    table.terminusNaptanIds,
    value,
  );
}

class RouteShapeTable extends _is.Table<int?> {
  RouteShapeTable({super.tableRelation}) : super(tableName: 'route_shape') {
    updateTable = RouteShapeUpdateTable(this);
    lineId = _is.ColumnString(
      'lineId',
      this,
    );
    direction = _is.ColumnEnum(
      'direction',
      this,
      _is.EnumSerialization.byName,
    );
    points = _is.ColumnSerializable<List<double>>(
      'points',
      this,
    );
    stopNaptanIds = _is.ColumnSerializable<List<String>>(
      'stopNaptanIds',
      this,
    );
    version = _is.ColumnString(
      'version',
      this,
    );
    updatedAt = _is.ColumnDateTime(
      'updatedAt',
      this,
    );
    terminusNaptanIds = _is.ColumnSerializable<List<String>>(
      'terminusNaptanIds',
      this,
    );
  }

  late final RouteShapeUpdateTable updateTable;

  late final _is.ColumnString lineId;

  late final _is.ColumnEnum<_ig4oj39u.RouteDirection> direction;

  /// The polyline flattened as [lat, lon, lat, lon, ...], in travel order.
  late final _is.ColumnSerializable<List<double>> points;

  /// NaPTAN ids of the stops in calling order.
  late final _is.ColumnSerializable<List<String>> stopNaptanIds;

  /// A hash of [points] and [stopNaptanIds]. The app caches a shape by it
  /// and sends it back as `knownVersion`.
  late final _is.ColumnString version;

  /// When the shape last changed. A refresh that finds nothing new leaves it.
  late final _is.ColumnDateTime updatedAt;

  /// NaPTAN ids of the last stop of each of the line's scheduled (`Regular`)
  /// routes in this direction, the stored branch's included. A bus whose
  /// trip ends at one runs a timetabled short route, so is not ending early.
  /// Not part of [version], so filling it leaves the app's cached copy
  /// current. Null on a row no refresh has filled since the field was added.
  late final _is.ColumnSerializable<List<String>> terminusNaptanIds;

  @override
  List<_is.Column> get columns => [
    id,
    lineId,
    direction,
    points,
    stopNaptanIds,
    version,
    updatedAt,
    terminusNaptanIds,
  ];
}

class RouteShapeInclude extends _is.IncludeObject {
  RouteShapeInclude._();

  @override
  Map<String, _is.Include?> get includes => {};

  @override
  _is.Table<int?> get table => RouteShape.t;
}

class RouteShapeIncludeList extends _is.IncludeList {
  RouteShapeIncludeList._({
    _is.WhereExpressionBuilder<RouteShapeTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(RouteShape.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => RouteShape.t;
}

class RouteShapeRepository {
  const RouteShapeRepository._();

  /// Returns a list of [RouteShape]s matching the given query parameters.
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
  Future<List<RouteShape>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<RouteShapeTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<RouteShapeTable>? orderBy,
    _is.OrderByListBuilder<RouteShapeTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<RouteShape>(
      where: where?.call(RouteShape.t),
      orderBy: orderBy?.call(RouteShape.t),
      orderByList: orderByList?.call(RouteShape.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [RouteShape]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `RouteShape.t`.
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
  _ida.Stream<List<RouteShape>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<RouteShapeTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<RouteShapeTable>? orderBy,
    _is.OrderByListBuilder<RouteShapeTable>? orderByList,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<RouteShape>(
      where: where?.call(RouteShape.t),
      orderBy: orderBy?.call(RouteShape.t),
      orderByList: orderByList?.call(RouteShape.t),
      limit: limit,
      offset: offset,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [RouteShape] matching the given query parameters.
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
  Future<RouteShape?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<RouteShapeTable>? where,
    int? offset,
    _is.OrderByBuilder<RouteShapeTable>? orderBy,
    _is.OrderByListBuilder<RouteShapeTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<RouteShape>(
      where: where?.call(RouteShape.t),
      orderBy: orderBy?.call(RouteShape.t),
      orderByList: orderByList?.call(RouteShape.t),
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [RouteShape] by its [id] or null if no such row exists.
  Future<RouteShape?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<RouteShape>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [RouteShape]s in the list and returns the inserted rows.
  ///
  /// The returned [RouteShape]s will have their `id` fields set.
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
  Future<List<RouteShape>> insert(
    _is.DatabaseSession session,
    List<RouteShape> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<RouteShape>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [RouteShape] and returns the inserted row.
  ///
  /// The returned [RouteShape] will have its `id` field set.
  Future<RouteShape> insertRow(
    _is.DatabaseSession session,
    RouteShape row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<RouteShape>(
      row,
      transaction: transaction,
    );
  }

  /// Upserts all [RouteShape]s in the list and returns the resulting rows.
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
  /// The returned [RouteShape]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<RouteShape>> upsert(
    _is.DatabaseSession session,
    List<RouteShape> rows, {
    required _is.ColumnSelections<RouteShapeTable> conflictColumns,
    _is.ColumnSelections<RouteShapeTable>? updateColumns,
    _is.WhereExpressionBuilder<RouteShapeTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<RouteShape>(
      rows,
      conflictColumns: conflictColumns(RouteShape.t),
      updateColumns: updateColumns?.call(RouteShape.t),
      updateWhere: updateWhere?.call(RouteShape.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [RouteShape] and returns the resulting row.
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
  /// The returned [RouteShape] will have its `id` field set.
  Future<RouteShape?> upsertRow(
    _is.DatabaseSession session,
    RouteShape row, {
    required _is.ColumnSelections<RouteShapeTable> conflictColumns,
    _is.ColumnSelections<RouteShapeTable>? updateColumns,
    _is.WhereExpressionBuilder<RouteShapeTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<RouteShape>(
      row,
      conflictColumns: conflictColumns(RouteShape.t),
      updateColumns: updateColumns?.call(RouteShape.t),
      updateWhere: updateWhere?.call(RouteShape.t),
      transaction: transaction,
    );
  }

  /// Updates all [RouteShape]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<RouteShape>> update(
    _is.DatabaseSession session,
    List<RouteShape> rows, {
    _is.ColumnSelections<RouteShapeTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<RouteShape>(
      rows,
      columns: columns?.call(RouteShape.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [RouteShape]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<RouteShape> updateRow(
    _is.DatabaseSession session,
    RouteShape row, {
    _is.ColumnSelections<RouteShapeTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<RouteShape>(
      row,
      columns: columns?.call(RouteShape.t),
      transaction: transaction,
    );
  }

  /// Updates a single [RouteShape] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<RouteShape?> updateById(
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<RouteShapeUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<RouteShape>(
      id,
      columnValues: columnValues(RouteShape.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [RouteShape]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<RouteShape>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<RouteShapeUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<RouteShapeTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<RouteShapeTable>? orderBy,
    _is.OrderByListBuilder<RouteShapeTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<RouteShape>(
      columnValues: columnValues(RouteShape.t.updateTable),
      where: where(RouteShape.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(RouteShape.t),
      orderByList: orderByList?.call(RouteShape.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [RouteShape]s in the list and returns the deleted rows.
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
  Future<List<RouteShape>> delete(
    _is.DatabaseSession session,
    List<RouteShape> rows, {
    _is.OrderByBuilder<RouteShapeTable>? orderBy,
    _is.OrderByListBuilder<RouteShapeTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<RouteShape>(
      rows,
      orderBy: orderBy?.call(RouteShape.t),
      orderByList: orderByList?.call(RouteShape.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [RouteShape].
  Future<RouteShape> deleteRow(
    _is.DatabaseSession session,
    RouteShape row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<RouteShape>(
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
  Future<List<RouteShape>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<RouteShapeTable> where,
    _is.OrderByBuilder<RouteShapeTable>? orderBy,
    _is.OrderByListBuilder<RouteShapeTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<RouteShape>(
      where: where(RouteShape.t),
      orderBy: orderBy?.call(RouteShape.t),
      orderByList: orderByList?.call(RouteShape.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<RouteShapeTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<RouteShape>(
      where: where?.call(RouteShape.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [RouteShape] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<RouteShapeTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<RouteShape>(
      where: where(RouteShape.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
