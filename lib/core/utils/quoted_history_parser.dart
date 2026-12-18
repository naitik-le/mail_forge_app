import 'package:flutter/foundation.dart';

import 'package:mail_forge/services/email/models/email_message.dart';

/// A single historical message parsed from a quoted reply or forward chain.
@immutable
class QuotedHistoryEntry {
  const QuotedHistoryEntry({
    this.from,
    this.senderName,
    this.senderEmail,
    this.sent,
    this.to = const <EmailParticipant>[],
    this.cc = const <EmailParticipant>[],
    this.subject,
    this.body = '',
  });

  final String? from;
  final String? senderName;
  final String? senderEmail;
  final String? sent;
  final List<EmailParticipant> to;
  final List<EmailParticipant> cc;
  final String? subject;
  final String body;

  bool get hasHeader =>
      (from != null && from!.isNotEmpty) ||
      (senderName != null && senderName!.isNotEmpty) ||
      (senderEmail != null && senderEmail!.isNotEmpty) ||
      (sent != null && sent!.isNotEmpty) ||
      to.isNotEmpty ||
      cc.isNotEmpty ||
      (subject != null && subject!.isNotEmpty);

  QuotedHistoryEntry copyWith({
    String? from,
    String? senderName,
    String? senderEmail,
    String? sent,
    List<EmailParticipant>? to,
    List<EmailParticipant>? cc,
    String? subject,
    String? body,
  }) {
    return QuotedHistoryEntry(
      from: from ?? this.from,
      senderName: senderName ?? this.senderName,
      senderEmail: senderEmail ?? this.senderEmail,
      sent: sent ?? this.sent,
      to: to ?? this.to,
      cc: cc ?? this.cc,
      subject: subject ?? this.subject,
      body: body ?? this.body,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is QuotedHistoryEntry &&
        other.from == from &&
        other.senderName == senderName &&
        other.senderEmail == senderEmail &&
        other.sent == sent &&
        listEquals(other.to, to) &&
        listEquals(other.cc, cc) &&
        other.subject == subject &&
        other.body == body;
  }

  @override
  int get hashCode => Object.hash(
    from,
    senderName,
    senderEmail,
    sent,
    Object.hashAll(to),
    Object.hashAll(cc),
    subject,
    body,
  );
}

/// Parses historical quoted attribution lines and header blocks from
/// Gmail, Outlook, Apple Mail, Thunderbird, and AquaMail formats.
abstract final class QuotedHistoryParser {
  static final RegExp _onWroteRegex = RegExp(
    r'^On\s+.+?\s+wrote:\s*$',
    caseSensitive: false,
  );

  static final RegExp _dividerRegex = RegExp(
    r'^(?:-{2,}\s*(?:Original Message|Forwarded message)\s*-{2,}|Begin forwarded message\s*:|[-_]{5,})\s*$',
    caseSensitive: false,
  );

  static final RegExp _headerLineRegex = RegExp(
    r'^(From|Sent|Date|To|Cc|Subject)\s*:\s*(.*)$',
    caseSensitive: false,
  );

  /// Splits a comma/semicolon-separated recipient string into [EmailParticipant]s,
  /// preserving commas inside quoted display names (e.g. `"Doe, John" <j@x.com>`).
  static List<EmailParticipant> parseRecipientList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <EmailParticipant>[];

    final parts = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    var angleDepth = 0;

    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (ch == '"') {
        inQuotes = !inQuotes;
        buf.write(ch);
      } else if (!inQuotes && ch == '<') {
        angleDepth++;
        buf.write(ch);
      } else if (!inQuotes && ch == '>' && angleDepth > 0) {
        angleDepth--;
        buf.write(ch);
      } else if (!inQuotes && angleDepth == 0 && (ch == ',' || ch == ';')) {
        final token = buf.toString().trim();
        if (token.isNotEmpty) parts.add(token);
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    final tail = buf.toString().trim();
    if (tail.isNotEmpty) parts.add(tail);

    final participants = <EmailParticipant>[];
    for (final part in parts) {
      final parsed = parseParticipant(part);
      if (parsed.email != null && parsed.email!.isNotEmpty) {
        participants.add(
          EmailParticipant(emailAddress: parsed.email!, displayName: parsed.name),
        );
      }
    }
    return List<EmailParticipant>.unmodifiable(participants);
  }

  /// Parses a single participant string (`"Name" <email>` or `email`) into name & email.
  static ({String? name, String? email}) parseParticipant(String? raw) {
    if (raw == null || raw.trim().isEmpty) return (name: null, email: null);
    final cleaned = raw
        .trim()
        .replaceAllMapped(
          RegExp(r'\[([^\]]+)\]\(mailto:[^)]+\)', caseSensitive: false),
          (m) => m.group(1) ?? '',
        );

    final angleMatch = RegExp(
      r'^(.*?)\s*<([^<>\s]+@[^<>\s]+\.[^<>\s]+)>\s*$',
    ).firstMatch(cleaned);
    if (angleMatch != null) {
      final email = angleMatch.group(2)!.trim();
      final name = _stripQuotes(angleMatch.group(1)!);
      return (
        name: (name.isEmpty || name.toLowerCase() == email.toLowerCase()) ? null : name,
        email: email,
      );
    }

    final plainMatch = RegExp(
      r'^([A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,})$',
    ).firstMatch(cleaned);
    if (plainMatch != null) {
      return (name: null, email: plainMatch.group(1)!.trim());
    }
    return (name: cleaned, email: null);
  }

  /// Parses [quotedText] (and optional leading [initialAttribution]) into
  /// structured [QuotedHistoryEntry] items. Returns an empty list if no
  /// historical header/attribution could be parsed safely.
  static List<QuotedHistoryEntry> parse(
    String quotedText, {
    String? initialAttribution,
  }) {
    final entries = <QuotedHistoryEntry>[];
    final lines = quotedText.split('\n');
    var i = 0;

    // Seed from initialAttribution if it is an `On ... wrote:` line.
    QuotedHistoryEntry? pendingAttr = parseAttributionLine(initialAttribution);
    var foundAnyHeader = pendingAttr != null;

    while (i < lines.length) {
      final trimmed = lines[i].trim();

      if (_dividerRegex.hasMatch(trimmed)) {
        i++;
        continue;
      }

      if (_onWroteRegex.hasMatch(trimmed)) {
        final attr = parseAttributionLine(trimmed);
        if (attr != null) {
          foundAnyHeader = true;
          i++;
          // Check if a From/Sent/To/Cc/Subject block follows immediately.
          final block = _tryParseHeaderBlock(lines, i);
          if (block != null) {
            entries.add(_merge(attr, block.entry));
            i = block.nextIndex;
          } else {
            entries.add(attr);
          }
          continue;
        }
      }

      final block = _tryParseHeaderBlock(lines, i);
      if (block != null) {
        foundAnyHeader = true;
        entries.add(_merge(pendingAttr, block.entry));
        pendingAttr = null;
        i = block.nextIndex;
        continue;
      }

      if (pendingAttr != null) {
        entries.add(pendingAttr);
        pendingAttr = null;
      }

      if (entries.isEmpty) {
        entries.add(QuotedHistoryEntry(body: lines[i]));
      } else {
        // Append body line to the latest entry.
        final last = entries.last;
        final nextBody = last.body.isEmpty ? lines[i] : '${last.body}\n${lines[i]}';
        entries[entries.length - 1] = last.copyWith(body: nextBody);
      }
      i++;
    }

    if (pendingAttr != null) {
      entries.add(pendingAttr);
    }

    if (!foundAnyHeader) {
      return const <QuotedHistoryEntry>[];
    }

    return entries
        .map((e) => e.copyWith(body: e.body.trim()))
        .where((e) => e.hasHeader || e.body.isNotEmpty)
        .toList(growable: false);
  }

  /// Parses an `On <date>, <sender> wrote:` attribution line.
  static QuotedHistoryEntry? parseAttributionLine(String? rawHeader) {
    if (rawHeader == null || rawHeader.trim().isEmpty) return null;
    final cleaned = rawHeader
        .trim()
        .replaceAllMapped(
          RegExp(r'\[([^\]]+)\]\(mailto:[^)]+\)', caseSensitive: false),
          (m) => m.group(1) ?? '',
        );

    final match = RegExp(r'^On\s+(.+?)\s+wrote:\s*$', caseSensitive: false)
        .firstMatch(cleaned);
    if (match == null) return null;

    final inner = match.group(1)!.trim();
    final emailMatch = RegExp(
      r'(?:<([^<>\s]+@[^<>\s]+\.[^<>\s]+)>|([A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}))\s*$',
    ).firstMatch(inner);
    if (emailMatch == null) return null;

    final email = (emailMatch.group(1) ?? emailMatch.group(2))!.trim();
    final beforeEmail = inner.substring(0, emailMatch.start).trim();

    String? sent;
    String? senderName;

    final commaSplit = RegExp(
      r'^(.+(?:\d{4}|:\d{2}(?::\d{2})?(?:\s*(?:AM|PM|GMT[+-]\d{2}:?\d{2}|UTC[+-]?\d{0,2}:?\d{0,2}|[+-]\d{4}))?))\s*,\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(beforeEmail);

    if (commaSplit != null) {
      sent = commaSplit.group(1)!.trim();
      senderName = _stripQuotes(commaSplit.group(2)!);
    } else {
      final timeEndSplit = RegExp(
        r'^(.+?\b(?:\d{1,2}:\d{2}(?::\d{2})?\s*(?:AM|PM|GMT[+-]\d{2}:?\d{2}|UTC[+-]?\d{0,2}:?\d{0,2}|[+-]\d{4})?|\d{4}))(?:\s+(.+))?$',
        caseSensitive: false,
      ).firstMatch(beforeEmail);
      if (timeEndSplit != null) {
        sent = timeEndSplit.group(1)!.trim();
        final rawName = timeEndSplit.group(2)?.trim();
        if (rawName != null && rawName.isNotEmpty) {
          senderName = _stripQuotes(rawName);
        }
      }
    }

    if (senderName != null &&
        (senderName.isEmpty || senderName.toLowerCase() == email.toLowerCase())) {
      senderName = null;
    }

    return QuotedHistoryEntry(
      from: senderName != null ? '$senderName <$email>' : email,
      senderName: senderName,
      senderEmail: email,
      sent: (sent != null && sent.isNotEmpty) ? sent : null,
    );
  }

  static ({QuotedHistoryEntry entry, int nextIndex})? _tryParseHeaderBlock(
    List<String> lines,
    int startIndex,
  ) {
    var i = startIndex;
    while (i < lines.length && lines[i].trim().isEmpty) {
      i++;
    }
    if (i >= lines.length) return null;

    final firstMatch = _headerLineRegex.firstMatch(lines[i].trim());
    if (firstMatch == null || firstMatch.group(1)!.toLowerCase() != 'from') {
      return null;
    }

    final parsed = <String, String>{};
    String? currentKey;
    var endIndex = i;

    for (var j = i; j < lines.length; j++) {
      final line = lines[j].trim();
      if (line.isEmpty) {
        final next = _nextNonEmpty(lines, j + 1);
        if (next != null && _headerLineRegex.hasMatch(next)) {
          endIndex = j + 1;
          continue;
        }
        endIndex = j + 1;
        break;
      }

      final match = _headerLineRegex.firstMatch(line);
      if (match != null) {
        final rawKey = match.group(1)!.toLowerCase();
        final key = rawKey == 'date' ? 'sent' : rawKey;
        final value = match.group(2)!.trim();
        if (value.isNotEmpty) parsed[key] = value;
        currentKey = key;
        endIndex = j + 1;
      } else if (currentKey != null &&
          !_dividerRegex.hasMatch(line) &&
          (line.contains('@') || line.startsWith('<') || line.startsWith('"'))) {
        final prev = parsed[currentKey] ?? '';
        parsed[currentKey] = prev.isEmpty ? line : '$prev $line';
        endIndex = j + 1;
      } else {
        break;
      }
    }

    if (parsed.length < 2) return null;

    final fromParsed = parseParticipant(parsed['from']);
    return (
      entry: QuotedHistoryEntry(
        from: parsed['from'],
        senderName: fromParsed.name,
        senderEmail: fromParsed.email,
        sent: parsed['sent'],
        to: parseRecipientList(parsed['to']),
        cc: parseRecipientList(parsed['cc']),
        subject: parsed['subject'],
      ),
      nextIndex: endIndex,
    );
  }

  static QuotedHistoryEntry _merge(
    QuotedHistoryEntry? base,
    QuotedHistoryEntry override,
  ) {
    if (base == null) return override;
    return base.copyWith(
      from: override.from,
      senderName: override.senderName,
      senderEmail: override.senderEmail,
      sent: override.sent,
      to: override.to.isNotEmpty ? override.to : null,
      cc: override.cc.isNotEmpty ? override.cc : null,
      subject: override.subject,
    );
  }

  static String? _nextNonEmpty(List<String> lines, int start) {
    for (var i = start; i < lines.length; i++) {
      final t = lines[i].trim();
      if (t.isNotEmpty) return t;
    }
    return null;
  }

  static String _stripQuotes(String value) {
    var v = value.trim();
    if (v.length >= 2 &&
        ((v.startsWith('"') && v.endsWith('"')) ||
            (v.startsWith("'") && v.endsWith("'")))) {
      v = v.substring(1, v.length - 1).trim();
    }
    return v;
  }
}
