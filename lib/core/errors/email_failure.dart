import 'package:flutter/foundation.dart';

/// Base failure type for email protocol, validation, storage, and auth errors.
///
/// Messages must remain user-safe and must never contain credentials,
/// passwords, OAuth tokens, or raw authentication payloads.
@immutable
sealed class EmailFailure implements Exception {
  const EmailFailure({
    required this.message,
    this.code,
    this.isRetryable = false,
  });

  final String message;
  final String? code;
  final bool isRetryable;

  @override
  String toString() =>
      code != null ? '$runtimeType($code): $message' : '$runtimeType: $message';
}

final class ValidationFailure extends EmailFailure {
  const ValidationFailure({
    required super.message,
    super.code = 'validation_error',
  });
}

final class ConnectionFailure extends EmailFailure {
  const ConnectionFailure({
    required super.message,
    super.code = 'connection_error',
    super.isRetryable = true,
  });
}

final class AuthenticationFailure extends EmailFailure {
  const AuthenticationFailure({
    required super.message,
    super.code = 'auth_error',
    this.requiresOAuth2 = false,
    this.mayRequireAppPassword = false,
  });

  final bool requiresOAuth2;
  final bool mayRequireAppPassword;
}

final class SecurityDowngradeFailure extends EmailFailure {
  const SecurityDowngradeFailure({
    required super.message,
    super.code = 'security_downgrade_blocked',
  });
}

final class DiscoveryFailure extends EmailFailure {
  const DiscoveryFailure({
    required super.message,
    super.code = 'discovery_failed',
    super.isRetryable = true,
  });
}

final class StorageFailure extends EmailFailure {
  const StorageFailure({required super.message, super.code = 'storage_error'});
}

final class ProtocolFailure extends EmailFailure {
  const ProtocolFailure({
    required super.message,
    super.code = 'protocol_error',
    super.isRetryable = false,
  });
}
