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

/// A call or live stream refused because this client has asked too often
/// just now, or holds too many streams open. Try again after
/// retryAfterSeconds.
abstract class RateLimitedException
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  RateLimitedException._({
    required this.message,
    required this.retryAfterSeconds,
  });

  factory RateLimitedException({
    required String message,
    required int retryAfterSeconds,
  }) = _RateLimitedExceptionImpl;

  factory RateLimitedException.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return RateLimitedException(
      message: jsonSerialization['message'] as String,
      retryAfterSeconds: jsonSerialization['retryAfterSeconds'] as int,
    );
  }

  String message;

  int retryAfterSeconds;

  /// Returns a shallow copy of this [RateLimitedException]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  RateLimitedException copyWith({
    String? message,
    int? retryAfterSeconds,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'RateLimitedException',
      'message': message,
      'retryAfterSeconds': retryAfterSeconds,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'RateLimitedException',
      'message': message,
      'retryAfterSeconds': retryAfterSeconds,
    };
  }

  @override
  String toString() {
    return 'RateLimitedException(message: $message, retryAfterSeconds: $retryAfterSeconds)';
  }
}

class _RateLimitedExceptionImpl extends RateLimitedException {
  _RateLimitedExceptionImpl({
    required String message,
    required int retryAfterSeconds,
  }) : super._(
         message: message,
         retryAfterSeconds: retryAfterSeconds,
       );

  /// Returns a shallow copy of this [RateLimitedException]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  RateLimitedException copyWith({
    String? message,
    int? retryAfterSeconds,
  }) {
    return RateLimitedException(
      message: message ?? this.message,
      retryAfterSeconds: retryAfterSeconds ?? this.retryAfterSeconds,
    );
  }
}
