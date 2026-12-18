import 'package:flutter/foundation.dart';

const Object _recipientUnset = Object();

/// Immutable email recipient model with reliable nullable `copyWith`.
@immutable
class EmailRecipient {
  const EmailRecipient({required this.emailAddress, this.displayName});

  final String emailAddress;
  final String? displayName;

  String get formattedLabel =>
      (displayName != null && displayName!.trim().isNotEmpty)
      ? '${displayName!.trim()} <$emailAddress>'
      : emailAddress;

  EmailRecipient copyWith({
    String? emailAddress,
    Object? displayName = _recipientUnset,
  }) {
    return EmailRecipient(
      emailAddress: emailAddress ?? this.emailAddress,
      displayName: identical(displayName, _recipientUnset)
          ? this.displayName
          : displayName as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'emailAddress': emailAddress,
    if (displayName != null) 'displayName': displayName,
  };

  factory EmailRecipient.fromJson(Map<String, dynamic> json) {
    return EmailRecipient(
      emailAddress: json['emailAddress'] as String,
      displayName: json['displayName'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailRecipient &&
        other.emailAddress.toLowerCase() == emailAddress.toLowerCase() &&
        other.displayName == displayName;
  }

  @override
  int get hashCode => Object.hash(emailAddress.toLowerCase(), displayName);
}
