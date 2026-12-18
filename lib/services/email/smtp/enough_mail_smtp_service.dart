import 'dart:io';

import 'package:enough_mail/enough_mail.dart' as em;

import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/utils/app_logger.dart';
import 'package:mail_forge/core/validation/connection_validator.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';

/// Encapsulates `enough_mail` [em.SmtpClient] and [em.MessageBuilder] for
/// MIME generation and SMTP sending.
class EnoughMailSmtpService {
  const EnoughMailSmtpService();

  /// Verifies SMTP connectivity and authentication without sending a message.
  Future<void> verifyConnection({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {
    final client = await _connectAndAuthenticate(
      account: account,
      credentials: credentials,
    );
    await _safeQuit(client);
  }

  /// Builds a MIME message (plain-text, HTML, and attachments) and sends it via SMTP.
  /// Returns the built [em.MimeMessage] so callers can optionally archive it to Sent.
  Future<em.MimeMessage> sendEmail({
    required EmailAccount account,
    required AccountCredentials credentials,
    required EmailSendRequest request,
  }) async {
    final client = await _connectAndAuthenticate(
      account: account,
      credentials: credentials,
    );

    try {
      final toList = request.to.map((p) => p.emailAddress).join(', ');
      final ccList = request.cc.map((p) => p.emailAddress).join(', ');
      final bodyPreview = (request.plainTextBody ?? '').trim();
      AppLogger.info(
        'SMTP',
        'Preparing email | from=${request.from.emailAddress} | to=[$toList]${ccList.isNotEmpty ? ' | cc=[$ccList]' : ''} | bccCount=${request.bcc.length} | subject="${request.subject}" | description="$bodyPreview" | attachments=${request.attachments.length}',
      );
      final mimeMessage = await _buildMimeMessage(request);
      AppLogger.info(
        'SMTP',
        'Sending MIME message (messageId=${mimeMessage.decodeHeaderValue('message-id') ?? 'unknown'})',
      );
      final response = await client.sendMessage(
        mimeMessage,
        from: em.MailAddress(
          request.from.displayName,
          request.from.emailAddress,
        ),
      );
      AppLogger.info(
        'SMTP',
        'SMTP sendMessage response: code=${response.code}, ok=${response.isOkStatus}, message=${response.message}',
      );
      if (!response.isOkStatus) {
        final code = response.code ?? 0;
        AppLogger.error(
          'SMTP',
          'SMTP server rejected message: code=${response.code} message=${response.message}',
        );
        throw ProtocolFailure(
          message:
              'SMTP server rejected the message (${response.code}: ${response.message ?? 'rejected'}).',
          isRetryable: code >= 400 && code < 500,
        );
      }
      return mimeMessage;
    } on em.SmtpException catch (e) {
      AppLogger.error('SMTP', 'sendMessage SmtpException: ${e.message}', e);
      throw ProtocolFailure(
        message: 'Failed to send email: ${e.message}',
        isRetryable: true,
      );
    } on EmailFailure catch (e) {
      AppLogger.error('SMTP', 'sendMessage EmailFailure: ${e.message}', e);
      rethrow;
    } catch (e, st) {
      AppLogger.error('SMTP', 'sendMessage unexpected error', e, st);
      throw ProtocolFailure(
        message: 'Failed to send email: $e',
        isRetryable: true,
      );
    } finally {
      await _safeQuit(client);
    }
  }

  Future<em.SmtpClient> _connectAndAuthenticate({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {
    final endpoint = account.outgoingServer;
    ConnectionValidator.validateEndpoint(endpoint);

    final client = em.SmtpClient(
      account.emailAddress.split('@').last,
      isLogEnabled: false,
      onBadCertificate: endpoint.allowUntrustedCertificate
          ? (X509Certificate cert) => cert.endValidity.isAfter(DateTime.now())
          : null,
    );

    try {
      AppLogger.info(
        'SMTP',
        'Connecting to ${endpoint.hostname}:${endpoint.port} (${endpoint.securityMode.name})',
      );
      await client.connectToServer(
        endpoint.hostname,
        endpoint.port,
        isSecure: endpoint.securityMode == TlsSecurityMode.sslTls,
      );
      await client.ehlo();
      AppLogger.info('SMTP', 'EHLO completed on ${endpoint.hostname}');

      if (endpoint.securityMode == TlsSecurityMode.startTls) {
        AppLogger.info('SMTP', 'Upgrading connection with STARTTLS');
        await client.startTls();
      }

      AppLogger.info(
        'SMTP',
        'Authenticating ${account.emailAddress} via ${credentials.authMethod.name}',
      );
      final em.SmtpResponse authResponse = switch (credentials) {
        PasswordCredentials(:final password) => await client.authenticate(
          account.username,
          password,
        ),
        OAuth2Credentials(:final accessToken) => await client.authenticate(
          account.username,
          accessToken,
          em.AuthMechanism.xoauth2,
        ),
      };

      if (!authResponse.isOkStatus) {
        AppLogger.error(
          'SMTP',
          'SMTP auth rejected with code ${authResponse.code}',
        );
        throw AuthenticationFailure(
          message:
              'SMTP authentication failed for ${account.emailAddress} (${authResponse.code}).',
          requiresOAuth2: account.providerInfo.supportsOAuth2,
          mayRequireAppPassword: account.providerInfo.supportsAppPasswords,
        );
      }

      AppLogger.info('SMTP', 'Authenticated ${account.emailAddress}');
      return client;
    } on HandshakeException catch (e) {
      AppLogger.error('SMTP', 'TLS handshake failed: ${e.message}', e);
      await _safeQuit(client);
      throw ConnectionFailure(
        message:
            'TLS certificate verification failed for ${endpoint.hostname}:${endpoint.port}. Enable "Trust unverified TLS certificate" if this server uses a self-signed or newer CA certificate.',
      );
    } on em.SmtpException catch (e) {
      AppLogger.error('SMTP', 'SMTP exception: ${e.message}', e);
      await _safeQuit(client);
      throw AuthenticationFailure(
        message: 'SMTP authentication error: ${e.message}',
        requiresOAuth2: account.providerInfo.supportsOAuth2,
        mayRequireAppPassword: account.providerInfo.supportsAppPasswords,
      );
    } on EmailFailure catch (e) {
      AppLogger.error('SMTP', 'Failure: ${e.message}', e);
      await _safeQuit(client);
      rethrow;
    } catch (e) {
      AppLogger.error(
        'SMTP',
        'Connection failed to ${endpoint.hostname}:${endpoint.port}',
        e,
      );
      await _safeQuit(client);
      throw ConnectionFailure(
        message:
            'Could not connect to SMTP server ${endpoint.hostname}:${endpoint.port}.',
      );
    }
  }

  /// Builds a [em.MimeMessage] from [request], exposed for unit testing.
  Future<em.MimeMessage> buildMimeMessageForTest(EmailSendRequest request) =>
      _buildMimeMessage(request);

  Future<em.MimeMessage> _buildMimeMessage(EmailSendRequest request) async {
    final domain = request.from.emailAddress.split('@').last;
    final generatedId =
        request.messageId ?? em.MessageBuilder.createMessageId(domain);

    final plainText = request.plainTextBody ?? '';
    final hasHtml =
        request.htmlBody != null && request.htmlBody!.trim().isNotEmpty;
    final hasAttachments = request.attachments.isNotEmpty;

    final em.MessageBuilder builder;
    if (hasAttachments) {
      builder = em.MessageBuilder.prepareMultipartMixedMessage(
        transferEncoding: em.TransferEncoding.quotedPrintable,
      )..addTextPlain(plainText);
      if (hasHtml) {
        builder.addTextHtml(request.htmlBody!);
      }
    } else if (hasHtml) {
      builder = em.MessageBuilder.prepareMultipartAlternativeMessage(
        plainText: plainText,
        htmlText: request.htmlBody!,
        transferEncoding: em.TransferEncoding.quotedPrintable,
      );
    } else {
      builder = em.MessageBuilder.prepareMessageWithMediaType(
        em.MediaSubtype.textPlain,
        transferEncoding: em.TransferEncoding.quotedPrintable,
      )..text = plainText;
    }

    builder
          ..from = [
            em.MailAddress(request.from.displayName, request.from.emailAddress),
          ]
          ..to = request.to
              .map((p) => em.MailAddress(p.displayName, p.emailAddress))
              .toList(growable: false)
          ..cc = request.cc
              .map((p) => em.MailAddress(p.displayName, p.emailAddress))
              .toList(growable: false)
          ..bcc = request.bcc
              .map((p) => em.MailAddress(p.displayName, p.emailAddress))
              .toList(growable: false)
          ..subject = request.subject
          ..messageId = generatedId;

    if (request.inReplyTo != null && request.inReplyTo!.trim().isNotEmpty) {
      builder.setHeader('In-Reply-To', request.inReplyTo!.trim());
    }
    if (request.references.isNotEmpty) {
      builder.setHeader('References', request.references.join(' '));
    }

    for (final attachment in request.attachments) {
      final mediaType = em.MediaType.fromText(attachment.mimeType);
      if (attachment.filePath != null && attachment.filePath!.isNotEmpty) {
        final file = File(attachment.filePath!);
        if (!file.existsSync()) {
          throw ValidationFailure(
            message:
                'Attachment "${attachment.fileName}" is missing or inaccessible.',
          );
        }
        await builder.addFile(
          file,
          mediaType,
          disposition: em.ContentDispositionHeader.from(
            em.ContentDisposition.attachment,
            filename: attachment.fileName,
          ),
        );
      } else if (attachment.bytes != null) {
        builder.addBinary(
          attachment.bytes!,
          mediaType,
          filename: attachment.fileName,
        );
      }
    }

    return builder.buildMimeMessage();
  }

  Future<void> _safeQuit(em.SmtpClient client) async {
    try {
      await client.quit();
    } catch (_) {
      // Ignore cleanup errors on quit.
    }
  }
}
