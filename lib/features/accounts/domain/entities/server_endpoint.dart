import 'package:flutter/foundation.dart';

/// Incoming mail protocol supported by an account endpoint.
enum IncomingProtocol { imap, pop3 }

/// Transport security mode for IMAP, POP3, and SMTP connections.
enum TlsSecurityMode {
  /// Implicit TLS from connection start (e.g. IMAPS 993, SMTPS 465, POP3S 995).
  sslTls,

  /// Plaintext handshake upgraded to TLS via STARTTLS (e.g. SMTP 587, IMAP 143).
  startTls,

  /// Unencrypted connection. Rejected by default unless explicitly permitted.
  none,
}

/// Provider-independent server endpoint configuration for incoming or outgoing mail.
@immutable
class ServerEndpointConfig {
  const ServerEndpointConfig({
    required this.hostname,
    required this.port,
    required this.securityMode,
    required this.isOutgoing,
    this.incomingProtocol,
    this.allowUntrustedCertificate = false,
  }) : assert(
         isOutgoing || incomingProtocol != null,
         'Incoming endpoints must specify an incomingProtocol.',
       );

  final String hostname;
  final int port;
  final TlsSecurityMode securityMode;
  final bool isOutgoing;
  final IncomingProtocol? incomingProtocol;
  final bool allowUntrustedCertificate;

  bool get isEncrypted => securityMode != TlsSecurityMode.none;

  ServerEndpointConfig copyWith({
    String? hostname,
    int? port,
    TlsSecurityMode? securityMode,
    bool? isOutgoing,
    IncomingProtocol? incomingProtocol,
    bool? allowUntrustedCertificate,
  }) {
    return ServerEndpointConfig(
      hostname: hostname ?? this.hostname,
      port: port ?? this.port,
      securityMode: securityMode ?? this.securityMode,
      isOutgoing: isOutgoing ?? this.isOutgoing,
      incomingProtocol: incomingProtocol ?? this.incomingProtocol,
      allowUntrustedCertificate:
          allowUntrustedCertificate ?? this.allowUntrustedCertificate,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ServerEndpointConfig &&
        other.hostname == hostname &&
        other.port == port &&
        other.securityMode == securityMode &&
        other.isOutgoing == isOutgoing &&
        other.incomingProtocol == incomingProtocol &&
        other.allowUntrustedCertificate == allowUntrustedCertificate;
  }

  @override
  int get hashCode => Object.hash(
    hostname,
    port,
    securityMode,
    isOutgoing,
    incomingProtocol,
    allowUntrustedCertificate,
  );
}
