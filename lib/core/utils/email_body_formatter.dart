import 'package:flutter/foundation.dart';

/// Structured historical email headers extracted from a quoted reply/forward block.
@immutable
class QuotedMessageHeader {
  const QuotedMessageHeader({
    this.from,
    this.senderName,
    this.senderEmail,
    this.sent,
    this.to,
    this.cc,
    this.subject,
  });

  final String? from;
  final String? senderName;
  final String? senderEmail;
  final String? sent;
  final String? to;
  final String? cc;
  final String? subject;

  bool get hasAny =>
      (from != null && from!.isNotEmpty) ||
      (senderName != null && senderName!.isNotEmpty) ||
      (senderEmail != null && senderEmail!.isNotEmpty) ||
      (sent != null && sent!.isNotEmpty) ||
      (to != null && to!.isNotEmpty) ||
      (cc != null && cc!.isNotEmpty) ||
      (subject != null && subject!.isNotEmpty);

  QuotedMessageHeader copyWith({
    String? from,
    String? senderName,
    String? senderEmail,
    String? sent,
    String? to,
    String? cc,
    String? subject,
  }) {
    return QuotedMessageHeader(
      from: from ?? this.from,
      senderName: senderName ?? this.senderName,
      senderEmail: senderEmail ?? this.senderEmail,
      sent: sent ?? this.sent,
      to: to ?? this.to,
      cc: cc ?? this.cc,
      subject: subject ?? this.subject,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is QuotedMessageHeader &&
        other.from == from &&
        other.senderName == senderName &&
        other.senderEmail == senderEmail &&
        other.sent == sent &&
        other.to == to &&
        other.cc == cc &&
        other.subject == subject;
  }

  @override
  int get hashCode => Object.hash(from, senderName, senderEmail, sent, to, cc, subject);
}

/// Parsed email body separating the primary message from any quoted reply.
@immutable
class EmailBodyParts {
  const EmailBodyParts({
    required this.mainBody,
    this.quotedHeader,
    this.quotedBody,
    this.quotedMessageHeader,
    this.quotedContentBody,
  });

  final String mainBody;
  final String? quotedHeader;
  final String? quotedBody;
  final QuotedMessageHeader? quotedMessageHeader;
  final String? quotedContentBody;

  bool get hasQuote =>
      (quotedBody != null && quotedBody!.trim().isNotEmpty) ||
      (quotedHeader != null && quotedHeader!.trim().isNotEmpty) ||
      (quotedMessageHeader != null && quotedMessageHeader!.hasAny);

  EmailBodyParts copyWith({
    String? mainBody,
    String? quotedHeader,
    String? quotedBody,
    QuotedMessageHeader? quotedMessageHeader,
    String? quotedContentBody,
  }) {
    return EmailBodyParts(
      mainBody: mainBody ?? this.mainBody,
      quotedHeader: quotedHeader ?? this.quotedHeader,
      quotedBody: quotedBody ?? this.quotedBody,
      quotedMessageHeader: quotedMessageHeader ?? this.quotedMessageHeader,
      quotedContentBody: quotedContentBody ?? this.quotedContentBody,
    );
  }
}

/// Formats plain-text and HTML email bodies into clean readable text and
/// separates Gmail/RFC-style quoted reply blocks.
abstract final class EmailBodyFormatter {
  static final RegExp _onWroteLineRegex = RegExp(
    r'^On\s+.+?wrote:\s*$',
    caseSensitive: false,
  );

  static final RegExp _inlineOnWroteRegex = RegExp(
    r'\s+(On\s+.+?wrote:)\s*(>.*)$',
    caseSensitive: false,
    dotAll: true,
  );

  static final RegExp _outlookDividerRegex = RegExp(
    r'^-{2,}\s*(Original Message|Forwarded message)\s*-{2,}\s*$',
    caseSensitive: false,
  );

  static final RegExp _dashedDividerRegex = RegExp(r'^[-_]{5,}\s*$');

  static final RegExp _headerLineRegex = RegExp(
    r'^(From|Sent|Date|To|Cc|Subject)\s*:\s*(.*)$',
    caseSensitive: false,
  );

  /// Extracts readable text from [plainText] (preferred) or [html], then
  /// separates the primary body from any quoted reply section.
  static EmailBodyParts parse({String? plainText, String? html}) {
    final normalized = _extractReadableText(plainText: plainText, html: html);
    if (normalized.isEmpty) {
      return const EmailBodyParts(mainBody: '');
    }

    final lines = normalized.split('\n');
    int? splitIndex;
    String? header;

    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (_onWroteLineRegex.hasMatch(trimmed) ||
          _outlookDividerRegex.hasMatch(trimmed)) {
        splitIndex = i;
        header = trimmed;
        break;
      }
      if (_dashedDividerRegex.hasMatch(trimmed) &&
          _hasHeaderBlockStartingNear(lines, i + 1)) {
        splitIndex = i;
        break;
      }
      if (i > 0 && _looksLikeHeaderBlockStart(lines, i)) {
        splitIndex = i;
        break;
      }
      if (trimmed.startsWith('>') && i > 0) {
        splitIndex = i;
        break;
      }
    }

    if (splitIndex != null) {
      final main = lines.sublist(0, splitIndex).join('\n').trim();
      final quoteStart = header != null ? splitIndex + 1 : splitIndex;
      final rawQuoteLines = lines.sublist(quoteStart);
      final cleanedQuote = _stripQuotePrefixes(rawQuoteLines).trim();

      if (main.isNotEmpty) {
        final extracted = _extractQuotedMessageHeader(cleanedQuote);
        final parsedHeader = _mergeQuotedHeaders(
          fromAttribution: _parseOnWroteHeader(header),
          fromBlock: extracted.header,
        );
        return EmailBodyParts(
          mainBody: main,
          quotedHeader: header,
          quotedBody: cleanedQuote.isNotEmpty ? cleanedQuote : null,
          quotedMessageHeader: parsedHeader,
          quotedContentBody: extracted.remainingBody,
        );
      }
    }

    // Handle single-line flattened replies like:
    // "I got it. On Wed, Dec 9, 2026 at 4:59 PM ... wrote: > Need to test..."
    final inlineMatch = _inlineOnWroteRegex.firstMatch(normalized);
    if (inlineMatch != null) {
      final main = normalized.substring(0, inlineMatch.start).trim();
      final inlineHeader = inlineMatch.group(1)?.trim();
      final inlineQuoteRaw = inlineMatch.group(2)?.trim() ?? '';
      final cleanedQuote = inlineQuoteRaw
          .replaceAll(RegExp(r'^>+\s*'), '')
          .replaceAll(RegExp(r'\s*>+\s*'), '\n')
          .trim();
      if (main.isNotEmpty) {
        final extracted = _extractQuotedMessageHeader(cleanedQuote);
        final parsedHeader = _mergeQuotedHeaders(
          fromAttribution: _parseOnWroteHeader(inlineHeader),
          fromBlock: extracted.header,
        );
        return EmailBodyParts(
          mainBody: main,
          quotedHeader: inlineHeader,
          quotedBody: cleanedQuote.isNotEmpty ? cleanedQuote : null,
          quotedMessageHeader: parsedHeader,
          quotedContentBody: extracted.remainingBody,
        );
      }
    }

    return EmailBodyParts(mainBody: normalized.trim());
  }

  /// Builds a concise single-line preview for list tiles, prioritizing [mainBody].
  static String buildListPreview({
    String? plainText,
    String? html,
    int maxLength = 140,
  }) {
    final parts = parse(plainText: plainText, html: html);
    final source = parts.mainBody.isNotEmpty
        ? parts.mainBody
        : (parts.quotedBody ?? '');
    if (source.isEmpty) return '';
    final collapsed = source.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.length <= maxLength) return collapsed;
    return '${collapsed.substring(0, maxLength - 1)}…';
  }

  /// Decodes common named and numeric HTML entities into plain characters.
  static String decodeHtmlEntities(String input) {
    if (!input.contains('&')) return input;
    const named = <String, String>{
      '&nbsp;': ' ',
      '&amp;': '&',
      '&lt;': '<',
      '&gt;': '>',
      '&quot;': '"',
      '&#39;': "'",
      '&apos;': "'",
      '&mdash;': '—',
      '&ndash;': '–',
      '&hellip;': '...',
      '&lsquo;': '‘',
      '&rsquo;': '’',
      '&ldquo;': '“',
      '&rdquo;': '”',
      '&bull;': '•',
      '&copy;': '©',
      '&reg;': '®',
      '&trade;': '™',
    };
    var output = input;
    named.forEach((entity, char) {
      output = output.replaceAll(entity, char);
    });
    output = output.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1)!);
      if (code == null || code <= 0 || code > 0x10FFFF) return m.group(0)!;
      return code == 160 ? ' ' : String.fromCharCode(code);
    });
    output = output.replaceAllMapped(RegExp(r'&#[xX]([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      if (code == null || code <= 0 || code > 0x10FFFF) return m.group(0)!;
      return code == 160 ? ' ' : String.fromCharCode(code);
    });
    return output;
  }

  static String _extractReadableText({String? plainText, String? html}) {
    final rawPlain = plainText?.trim();
    if (rawPlain != null && rawPlain.isNotEmpty) {
      return rawPlain
          .replaceAll('\r\n', '\n')
          .replaceAll('\r', '\n')
          .replaceAll(RegExp(r'\n{3,}'), '\n\n')
          .trim();
    }

    final rawHtml = html?.trim();
    if (rawHtml == null || rawHtml.isEmpty) return '';

    final strippedTags = rawHtml
        .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
        .replaceAll(
          RegExp(r'<head[^>]*>.*?</head>', dotAll: true, caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'<style[^>]*>.*?</style>', dotAll: true, caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(
            r'<script[^>]*>.*?</script>',
            dotAll: true,
            caseSensitive: false,
          ),
          '',
        )
        .replaceAllMapped(
          RegExp(
            r'''<a\b[^>]*href\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))[^>]*>(.*?)</a>''',
            dotAll: true,
            caseSensitive: false,
          ),
          (m) {
            final href = (m.group(1) ?? m.group(2) ?? m.group(3) ?? '').trim();
            final inner = (m.group(4) ?? '').replaceAll(RegExp(r'<[^>]*>'), '').trim();
            if (href.isEmpty) return inner;
            if (href.toLowerCase().startsWith('mailto:')) {
              return inner.isNotEmpty ? inner : href.substring(7);
            }
            if (inner.isEmpty || inner == href) return href;
            return '$inner ($href)';
          },
        )
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<hr\b[^>]*>', caseSensitive: false), '\n---\n')
        .replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '\n• ')
        .replaceAll(RegExp(r'</(td|th)>', caseSensitive: false), ' ')
        .replaceAll(
          RegExp(r'</(p|div|li|tr|h[1-6]|blockquote)>', caseSensitive: false),
          '\n',
        )
        .replaceAll(RegExp(r'<[^>]*>'), '');

    final decoded = decodeHtmlEntities(strippedTags);

    return decoded
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static String _stripQuotePrefixes(List<String> lines) {
    final cleaned = lines
        .map((line) => line.replaceFirst(RegExp(r'^\s*(>\s*)+'), '').trimRight())
        .toList(growable: false);
    return cleaned.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n');
  }

  static bool _hasHeaderBlockStartingNear(List<String> lines, int startIndex) {
    for (var i = startIndex; i < lines.length && i < startIndex + 3; i++) {
      if (lines[i].trim().isEmpty) continue;
      return _looksLikeHeaderBlockStart(lines, i);
    }
    return false;
  }

  static bool _looksLikeHeaderBlockStart(List<String> lines, int index) {
    final first = _headerLineRegex.firstMatch(lines[index].trim());
    if (first == null) return false;
    final firstKey = first.group(1)!.toLowerCase();
    if (firstKey != 'from') return false;

    var matchedKeys = 1;
    var sawBlank = false;
    for (var j = index + 1; j < lines.length && j < index + 12; j++) {
      final t = lines[j].trim();
      if (t.isEmpty) {
        if (sawBlank) break;
        sawBlank = true;
        continue;
      }
      sawBlank = false;
      final m = _headerLineRegex.firstMatch(t);
      if (m != null) {
        matchedKeys++;
        if (matchedKeys >= 2) return true;
      } else {
        break;
      }
    }
    return false;
  }

  static ({QuotedMessageHeader? header, String? remainingBody})
      _extractQuotedMessageHeader(String quotedText) {
    if (quotedText.trim().isEmpty) {
      return (header: null, remainingBody: null);
    }

    final lines = quotedText.split('\n');
    var start = 0;
    while (start < lines.length &&
        (lines[start].trim().isEmpty ||
            _dashedDividerRegex.hasMatch(lines[start].trim()) ||
            _outlookDividerRegex.hasMatch(lines[start].trim()))) {
      start++;
    }

    if (start >= lines.length) {
      return (header: null, remainingBody: quotedText.trim());
    }

    final parsed = <String, String>{};
    String? currentKey;
    var endIndex = start;

    for (var i = start; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) {
        // HTML <div> blocks often insert a blank line between header lines;
        // continue if the next non-empty line is also a header field.
        final nextNonEmpty = _nextNonEmptyLine(lines, i + 1);
        if (nextNonEmpty != null && _headerLineRegex.hasMatch(nextNonEmpty)) {
          endIndex = i + 1;
          continue;
        }
        endIndex = i + 1;
        break;
      }

      final match = _headerLineRegex.firstMatch(line);
      if (match != null) {
        final rawKey = match.group(1)!.toLowerCase();
        final key = rawKey == 'date' ? 'sent' : rawKey;
        final value = match.group(2)!.trim();
        if (value.isNotEmpty) {
          parsed[key] = value;
        }
        currentKey = key;
        endIndex = i + 1;
      } else if (currentKey != null &&
          !_dashedDividerRegex.hasMatch(line) &&
          (line.contains('@') || line.startsWith('<') || line.startsWith('"'))) {
        // Handle wrapped recipient continuation lines.
        final existing = parsed[currentKey] ?? '';
        parsed[currentKey] = existing.isEmpty ? line : '$existing $line';
        endIndex = i + 1;
      } else {
        break;
      }
    }

    if (parsed.length < 2) {
      return (header: null, remainingBody: quotedText.trim());
    }

    final fromRaw = parsed['from'];
    final fromParsed = _parseParticipantText(fromRaw);

    final header = QuotedMessageHeader(
      from: fromRaw,
      senderName: fromParsed.name,
      senderEmail: fromParsed.email,
      sent: parsed['sent'],
      to: parsed['to'],
      cc: parsed['cc'],
      subject: parsed['subject'],
    );

    final remaining = lines.sublist(endIndex).join('\n').trim();
    return (
      header: header.hasAny ? header : null,
      remainingBody: remaining.isNotEmpty ? remaining : null,
    );
  }

  static QuotedMessageHeader? _mergeQuotedHeaders({
    QuotedMessageHeader? fromAttribution,
    QuotedMessageHeader? fromBlock,
  }) {
    if (fromAttribution == null) return fromBlock;
    if (fromBlock == null) return fromAttribution;
    return fromAttribution.copyWith(
      from: fromBlock.from,
      senderName: fromBlock.senderName,
      senderEmail: fromBlock.senderEmail,
      sent: fromBlock.sent,
      to: fromBlock.to,
      cc: fromBlock.cc,
      subject: fromBlock.subject,
    );
  }

  /// Parses Gmail/Apple Mail/RFC attribution lines such as:
  /// - `On 30 April 2024 17:36:13 GMT+05:30, "test@hhpharma.com" <test@hhpharma.com> wrote:`
  /// - `On Wed, Dec 9, 2026 at 4:59 PM demo@hhpharma.com <demo@hhpharma.com> wrote:`
  /// - `On 1 May 2024 at 12:00 pm, Alice <alice@example.com> wrote:`
  static QuotedMessageHeader? _parseOnWroteHeader(String? rawHeader) {
    if (rawHeader == null || rawHeader.trim().isEmpty) return null;
    final cleaned = rawHeader
        .trim()
        // Normalize markdown mailto links if present: [a@b.com](mailto:a@b.com) -> a@b.com
        .replaceAllMapped(
          RegExp(r'\[([^\]]+)\]\(mailto:[^)]+\)', caseSensitive: false),
          (m) => m.group(1) ?? '',
        );

    final match = RegExp(
      r'^On\s+(.+?)\s+wrote:\s*$',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (match == null) return null;

    final inner = match.group(1)!.trim();
    final emailMatch = RegExp(
      r'(?:<([^<>\s]+@[^<>\s]+\.[^<>\s]+)>|([A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}))\s*$',
    ).firstMatch(inner);
    if (emailMatch == null) return null;

    final email = (emailMatch.group(1) ?? emailMatch.group(2))!.trim();
    final beforeEmail = inner.substring(0, emailMatch.start).trim();

    // Split date/time from sender name when separated by comma or time-end token.
    String? sent;
    String? senderName;

    final commaSplit = RegExp(
      r'^(.+?(?:\d{4}|:\d{2}(?::\d{2})?(?:\s*(?:AM|PM|GMT[+-]\d{2}:?\d{2}|UTC[+-]?\d{0,2}:?\d{0,2}|[+-]\d{4}))?))\s*,\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(beforeEmail);

    if (commaSplit != null) {
      sent = commaSplit.group(1)!.trim();
      senderName = _stripSurroundingQuotes(commaSplit.group(2)!.trim());
    } else {
      final timeEndSplit = RegExp(
        r'^(.+?\b(?:\d{1,2}:\d{2}(?::\d{2})?\s*(?:AM|PM|GMT[+-]\d{2}:?\d{2}|UTC[+-]?\d{0,2}:?\d{0,2}|[+-]\d{4})?|\d{4}))(?:\s+(.+))?$',
        caseSensitive: false,
      ).firstMatch(beforeEmail);
      if (timeEndSplit != null) {
        sent = timeEndSplit.group(1)!.trim();
        final rawName = timeEndSplit.group(2)?.trim();
        if (rawName != null && rawName.isNotEmpty) {
          senderName = _stripSurroundingQuotes(rawName);
        }
      }
    }

    if (senderName != null &&
        (senderName.isEmpty || senderName.toLowerCase() == email.toLowerCase())) {
      senderName = null;
    }

    final formattedFrom = senderName != null ? '$senderName <$email>' : email;

    return QuotedMessageHeader(
      from: formattedFrom,
      senderName: senderName,
      senderEmail: email,
      sent: (sent != null && sent.isNotEmpty) ? sent : null,
    );
  }

  static ({String? name, String? email}) _parseParticipantText(String? raw) {
    if (raw == null || raw.trim().isEmpty) return (name: null, email: null);
    final trimmed = raw.trim();
    final m = RegExp(
      r'^(.*?)\s*<([^<>\s]+@[^<>\s]+\.[^<>\s]+)>\s*$',
    ).firstMatch(trimmed);
    if (m != null) {
      final email = m.group(2)!.trim();
      var name = _stripSurroundingQuotes(m.group(1)!.trim());
      if (name.isEmpty || name.toLowerCase() == email.toLowerCase()) {
        name = '';
      }
      return (name: name.isEmpty ? null : name, email: email);
    }
    final plainEmail = RegExp(
      r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
    ).firstMatch(trimmed);
    if (plainEmail != null) {
      return (name: null, email: trimmed);
    }
    return (name: trimmed, email: null);
  }

  static String _stripSurroundingQuotes(String value) {
    var v = value.trim();
    if (v.length >= 2 &&
        ((v.startsWith('"') && v.endsWith('"')) ||
            (v.startsWith("'") && v.endsWith("'")))) {
      v = v.substring(1, v.length - 1).trim();
    }
    return v;
  }

  static String? _nextNonEmptyLine(List<String> lines, int start) {
    for (var i = start; i < lines.length; i++) {
      final t = lines[i].trim();
      if (t.isNotEmpty) return t;
    }
    return null;
  }
}
