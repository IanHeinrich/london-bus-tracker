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
import 'package:serverpod_client/serverpod_client.dart' as _isc;

/// A query the server refuses as malformed or too large: a viewport that is
/// inverted, out of range or larger than a phone screen could sensibly show,
/// or one naming more lines or stops than a call takes.
abstract class InvalidBoundsException
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  InvalidBoundsException._({required this.message});

  factory InvalidBoundsException({required String message}) =
      _InvalidBoundsExceptionImpl;

  factory InvalidBoundsException.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return InvalidBoundsException(
      message: jsonSerialization['message'] as String,
    );
  }

  String message;

  /// Returns a shallow copy of this [InvalidBoundsException]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  InvalidBoundsException copyWith({String? message});
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'InvalidBoundsException',
      'message': message,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'InvalidBoundsException',
      'message': message,
    };
  }

  @override
  String toString() {
    return 'InvalidBoundsException(message: $message)';
  }
}

class _InvalidBoundsExceptionImpl extends InvalidBoundsException {
  _InvalidBoundsExceptionImpl({required String message})
    : super._(message: message);

  /// Returns a shallow copy of this [InvalidBoundsException]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  InvalidBoundsException copyWith({String? message}) {
    return InvalidBoundsException(message: message ?? this.message);
  }
}
