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

/// One TfL traffic camera (JamCam), as the hourly refresh last listed it.
abstract class TrafficCamera
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
  TrafficCamera._({
    this.id,
    required this.cameraId,
    required this.name,
    this.view,
    required this.lat,
    required this.lon,
    required this.available,
    this.imageUrl,
    this.videoUrl,
    required this.updatedAt,
  });

  factory TrafficCamera({
    int? id,
    required String cameraId,
    required String name,
    String? view,
    required double lat,
    required double lon,
    required bool available,
    String? imageUrl,
    String? videoUrl,
    required DateTime updatedAt,
  }) = _TrafficCameraImpl;

  factory TrafficCamera.fromJson(Map<String, dynamic> jsonSerialization) {
    return TrafficCamera(
      id: jsonSerialization['id'] as int?,
      cameraId: jsonSerialization['cameraId'] as String,
      name: jsonSerialization['name'] as String,
      view: jsonSerialization['view'] as String?,
      lat: (jsonSerialization['lat'] as num).toDouble(),
      lon: (jsonSerialization['lon'] as num).toDouble(),
      available: _is.BoolJsonExtension.fromJson(jsonSerialization['available']),
      imageUrl: jsonSerialization['imageUrl'] as String?,
      videoUrl: jsonSerialization['videoUrl'] as String?,
      updatedAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['updatedAt'],
      ),
    );
  }

  static final t = TrafficCameraTable();

  static const db = TrafficCameraRepository._();

  @override
  int? id;

  /// TfL's id without its `JamCams_` prefix, e.g. `00001.07450`.
  String cameraId;

  /// TfL's name for the camera, e.g. `A406 Billet Upass E`.
  String name;

  /// TfL's free text for which way the camera faces, e.g.
  /// `East Facing (Home)`, when it has any.
  String? view;

  double lat;

  double lon;

  /// Whether TfL lists the camera as working and its still is on the
  /// JamCam bucket. Only available cameras are served.
  bool available;

  /// The still on TfL's JamCam bucket; null when the feed gave none there.
  String? imageUrl;

  /// The 10 s clip on TfL's JamCam bucket; null when the feed gave none
  /// there.
  String? videoUrl;

  /// When the row last changed. A refresh that finds nothing new leaves it.
  DateTime updatedAt;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [TrafficCamera]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  TrafficCamera copyWith({
    int? id,
    String? cameraId,
    String? name,
    String? view,
    double? lat,
    double? lon,
    bool? available,
    String? imageUrl,
    String? videoUrl,
    DateTime? updatedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'TrafficCamera',
      if (id != null) 'id': id,
      'cameraId': cameraId,
      'name': name,
      if (view != null) 'view': view,
      'lat': lat,
      'lon': lon,
      'available': available,
      if (imageUrl != null) 'imageUrl': imageUrl,
      if (videoUrl != null) 'videoUrl': videoUrl,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'TrafficCamera',
      if (id != null) 'id': id,
      'cameraId': cameraId,
      'name': name,
      if (view != null) 'view': view,
      'lat': lat,
      'lon': lon,
      'available': available,
      'updatedAt': updatedAt.toJson(),
    };
  }

  static TrafficCameraInclude include() {
    return TrafficCameraInclude._();
  }

  static TrafficCameraIncludeList includeList({
    _is.WhereExpressionBuilder<TrafficCameraTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<TrafficCameraTable>? orderBy,
    _is.OrderByListBuilder<TrafficCameraTable>? orderByList,
    TrafficCameraInclude? include,
  }) {
    return TrafficCameraIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(TrafficCamera.t),
      orderByList: orderByList?.call(TrafficCamera.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _TrafficCameraImpl extends TrafficCamera {
  _TrafficCameraImpl({
    int? id,
    required String cameraId,
    required String name,
    String? view,
    required double lat,
    required double lon,
    required bool available,
    String? imageUrl,
    String? videoUrl,
    required DateTime updatedAt,
  }) : super._(
         id: id,
         cameraId: cameraId,
         name: name,
         view: view,
         lat: lat,
         lon: lon,
         available: available,
         imageUrl: imageUrl,
         videoUrl: videoUrl,
         updatedAt: updatedAt,
       );

  /// Returns a shallow copy of this [TrafficCamera]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  TrafficCamera copyWith({
    Object? id = _Undefined,
    String? cameraId,
    String? name,
    Object? view = _Undefined,
    double? lat,
    double? lon,
    bool? available,
    Object? imageUrl = _Undefined,
    Object? videoUrl = _Undefined,
    DateTime? updatedAt,
  }) {
    return TrafficCamera(
      id: id is int? ? id : this.id,
      cameraId: cameraId ?? this.cameraId,
      name: name ?? this.name,
      view: view is String? ? view : this.view,
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      available: available ?? this.available,
      imageUrl: imageUrl is String? ? imageUrl : this.imageUrl,
      videoUrl: videoUrl is String? ? videoUrl : this.videoUrl,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class TrafficCameraUpdateTable extends _is.UpdateTable<TrafficCameraTable> {
  TrafficCameraUpdateTable(super.table);

  _is.ColumnValue<String, String> cameraId(String value) => _is.ColumnValue(
    table.cameraId,
    value,
  );

  _is.ColumnValue<String, String> name(String value) => _is.ColumnValue(
    table.name,
    value,
  );

  _is.ColumnValue<String, String> view(String? value) => _is.ColumnValue(
    table.view,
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

  _is.ColumnValue<bool, bool> available(bool value) => _is.ColumnValue(
    table.available,
    value,
  );

  _is.ColumnValue<String, String> imageUrl(String? value) => _is.ColumnValue(
    table.imageUrl,
    value,
  );

  _is.ColumnValue<String, String> videoUrl(String? value) => _is.ColumnValue(
    table.videoUrl,
    value,
  );

  _is.ColumnValue<DateTime, DateTime> updatedAt(DateTime value) =>
      _is.ColumnValue(
        table.updatedAt,
        value,
      );
}

class TrafficCameraTable extends _is.Table<int?> {
  TrafficCameraTable({super.tableRelation})
    : super(tableName: 'traffic_camera') {
    updateTable = TrafficCameraUpdateTable(this);
    cameraId = _is.ColumnString(
      'cameraId',
      this,
    );
    name = _is.ColumnString(
      'name',
      this,
    );
    view = _is.ColumnString(
      'view',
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
    available = _is.ColumnBool(
      'available',
      this,
    );
    imageUrl = _is.ColumnString(
      'imageUrl',
      this,
    );
    videoUrl = _is.ColumnString(
      'videoUrl',
      this,
    );
    updatedAt = _is.ColumnDateTime(
      'updatedAt',
      this,
    );
  }

  late final TrafficCameraUpdateTable updateTable;

  /// TfL's id without its `JamCams_` prefix, e.g. `00001.07450`.
  late final _is.ColumnString cameraId;

  /// TfL's name for the camera, e.g. `A406 Billet Upass E`.
  late final _is.ColumnString name;

  /// TfL's free text for which way the camera faces, e.g.
  /// `East Facing (Home)`, when it has any.
  late final _is.ColumnString view;

  late final _is.ColumnDouble lat;

  late final _is.ColumnDouble lon;

  /// Whether TfL lists the camera as working and its still is on the
  /// JamCam bucket. Only available cameras are served.
  late final _is.ColumnBool available;

  /// The still on TfL's JamCam bucket; null when the feed gave none there.
  late final _is.ColumnString imageUrl;

  /// The 10 s clip on TfL's JamCam bucket; null when the feed gave none
  /// there.
  late final _is.ColumnString videoUrl;

  /// When the row last changed. A refresh that finds nothing new leaves it.
  late final _is.ColumnDateTime updatedAt;

  @override
  List<_is.Column> get columns => [
    id,
    cameraId,
    name,
    view,
    lat,
    lon,
    available,
    imageUrl,
    videoUrl,
    updatedAt,
  ];
}

class TrafficCameraInclude extends _is.IncludeObject {
  TrafficCameraInclude._();

  @override
  Map<String, _is.Include?> get includes => {};

  @override
  _is.Table<int?> get table => TrafficCamera.t;
}

class TrafficCameraIncludeList extends _is.IncludeList {
  TrafficCameraIncludeList._({
    _is.WhereExpressionBuilder<TrafficCameraTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(TrafficCamera.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => TrafficCamera.t;
}

class TrafficCameraRepository {
  const TrafficCameraRepository._();

  /// Returns a list of [TrafficCamera]s matching the given query parameters.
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
  Future<List<TrafficCamera>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<TrafficCameraTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<TrafficCameraTable>? orderBy,
    _is.OrderByListBuilder<TrafficCameraTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<TrafficCamera>(
      where: where?.call(TrafficCamera.t),
      orderBy: orderBy?.call(TrafficCamera.t),
      orderByList: orderByList?.call(TrafficCamera.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [TrafficCamera]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `TrafficCamera.t`.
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
  _ida.Stream<List<TrafficCamera>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<TrafficCameraTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<TrafficCameraTable>? orderBy,
    _is.OrderByListBuilder<TrafficCameraTable>? orderByList,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<TrafficCamera>(
      where: where?.call(TrafficCamera.t),
      orderBy: orderBy?.call(TrafficCamera.t),
      orderByList: orderByList?.call(TrafficCamera.t),
      limit: limit,
      offset: offset,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [TrafficCamera] matching the given query parameters.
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
  Future<TrafficCamera?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<TrafficCameraTable>? where,
    int? offset,
    _is.OrderByBuilder<TrafficCameraTable>? orderBy,
    _is.OrderByListBuilder<TrafficCameraTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<TrafficCamera>(
      where: where?.call(TrafficCamera.t),
      orderBy: orderBy?.call(TrafficCamera.t),
      orderByList: orderByList?.call(TrafficCamera.t),
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [TrafficCamera] by its [id] or null if no such row exists.
  Future<TrafficCamera?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<TrafficCamera>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [TrafficCamera]s in the list and returns the inserted rows.
  ///
  /// The returned [TrafficCamera]s will have their `id` fields set.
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
  Future<List<TrafficCamera>> insert(
    _is.DatabaseSession session,
    List<TrafficCamera> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<TrafficCamera>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [TrafficCamera] and returns the inserted row.
  ///
  /// The returned [TrafficCamera] will have its `id` field set.
  Future<TrafficCamera> insertRow(
    _is.DatabaseSession session,
    TrafficCamera row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<TrafficCamera>(
      row,
      transaction: transaction,
    );
  }

  /// Upserts all [TrafficCamera]s in the list and returns the resulting rows.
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
  /// The returned [TrafficCamera]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<TrafficCamera>> upsert(
    _is.DatabaseSession session,
    List<TrafficCamera> rows, {
    required _is.ColumnSelections<TrafficCameraTable> conflictColumns,
    _is.ColumnSelections<TrafficCameraTable>? updateColumns,
    _is.WhereExpressionBuilder<TrafficCameraTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<TrafficCamera>(
      rows,
      conflictColumns: conflictColumns(TrafficCamera.t),
      updateColumns: updateColumns?.call(TrafficCamera.t),
      updateWhere: updateWhere?.call(TrafficCamera.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [TrafficCamera] and returns the resulting row.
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
  /// The returned [TrafficCamera] will have its `id` field set.
  Future<TrafficCamera?> upsertRow(
    _is.DatabaseSession session,
    TrafficCamera row, {
    required _is.ColumnSelections<TrafficCameraTable> conflictColumns,
    _is.ColumnSelections<TrafficCameraTable>? updateColumns,
    _is.WhereExpressionBuilder<TrafficCameraTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<TrafficCamera>(
      row,
      conflictColumns: conflictColumns(TrafficCamera.t),
      updateColumns: updateColumns?.call(TrafficCamera.t),
      updateWhere: updateWhere?.call(TrafficCamera.t),
      transaction: transaction,
    );
  }

  /// Updates all [TrafficCamera]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<TrafficCamera>> update(
    _is.DatabaseSession session,
    List<TrafficCamera> rows, {
    _is.ColumnSelections<TrafficCameraTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<TrafficCamera>(
      rows,
      columns: columns?.call(TrafficCamera.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [TrafficCamera]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<TrafficCamera> updateRow(
    _is.DatabaseSession session,
    TrafficCamera row, {
    _is.ColumnSelections<TrafficCameraTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<TrafficCamera>(
      row,
      columns: columns?.call(TrafficCamera.t),
      transaction: transaction,
    );
  }

  /// Updates a single [TrafficCamera] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<TrafficCamera?> updateById(
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<TrafficCameraUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<TrafficCamera>(
      id,
      columnValues: columnValues(TrafficCamera.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [TrafficCamera]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<TrafficCamera>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<TrafficCameraUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<TrafficCameraTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<TrafficCameraTable>? orderBy,
    _is.OrderByListBuilder<TrafficCameraTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<TrafficCamera>(
      columnValues: columnValues(TrafficCamera.t.updateTable),
      where: where(TrafficCamera.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(TrafficCamera.t),
      orderByList: orderByList?.call(TrafficCamera.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [TrafficCamera]s in the list and returns the deleted rows.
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
  Future<List<TrafficCamera>> delete(
    _is.DatabaseSession session,
    List<TrafficCamera> rows, {
    _is.OrderByBuilder<TrafficCameraTable>? orderBy,
    _is.OrderByListBuilder<TrafficCameraTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<TrafficCamera>(
      rows,
      orderBy: orderBy?.call(TrafficCamera.t),
      orderByList: orderByList?.call(TrafficCamera.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [TrafficCamera].
  Future<TrafficCamera> deleteRow(
    _is.DatabaseSession session,
    TrafficCamera row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<TrafficCamera>(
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
  Future<List<TrafficCamera>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<TrafficCameraTable> where,
    _is.OrderByBuilder<TrafficCameraTable>? orderBy,
    _is.OrderByListBuilder<TrafficCameraTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<TrafficCamera>(
      where: where(TrafficCamera.t),
      orderBy: orderBy?.call(TrafficCamera.t),
      orderByList: orderByList?.call(TrafficCamera.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<TrafficCameraTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<TrafficCamera>(
      where: where?.call(TrafficCamera.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [TrafficCamera] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<TrafficCameraTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<TrafficCamera>(
      where: where(TrafficCamera.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
