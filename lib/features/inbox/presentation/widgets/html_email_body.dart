import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';
import 'package:mail_forge/core/utils/email_body_formatter.dart';
import 'package:mail_forge/services/email/models/email_message.dart';

/// Pure-Flutter HTML email renderer supporting headings, inline formatting,
/// clickable links, lists, blockquotes, tables, and inline `cid:`, `data:`,
/// and `https://` images.
class HtmlEmailBody extends StatefulWidget {
  const HtmlEmailBody({
    super.key,
    required this.html,
    this.attachments = const <EmailAttachmentMeta>[],
    this.onEmailTap,
    this.onImageTap,
  });

  final String html;
  final List<EmailAttachmentMeta> attachments;
  final ValueChanged<String>? onEmailTap;
  final void Function({
    required String title,
    Uint8List? bytes,
    String? imageUrl,
    EmailAttachmentMeta? attachment,
  })?
  onImageTap;

  @override
  State<HtmlEmailBody> createState() => _HtmlEmailBodyState();
}

class _HtmlEmailBodyState extends State<HtmlEmailBody> {
  final List<TapGestureRecognizer> _recognizers = [];
  final ValueNotifier<bool> _quoteExpanded = ValueNotifier<bool>(false);
  Map<String, Map<String, String>> _sheetRules =
      const <String, Map<String, String>>{};

  @override
  void dispose() {
    _clearRecognizers();
    _quoteExpanded.dispose();
    super.dispose();
  }

  void _clearRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();
    _sheetRules = _parseStyleBlocks(widget.html);
    final split = _splitHtmlQuote(widget.html);
    final mainNodes = _HtmlParser.parse(split.mainHtml);
    final hasQuote =
        split.quoteHtml != null && split.quoteHtml!.trim().isNotEmpty;
    final quoteNodes = hasQuote
        ? _HtmlParser.parse(split.quoteHtml!)
        : const <_HtmlNode>[];

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final baseStyle =
        theme.textTheme.bodyMedium?.copyWith(fontSize: 13.5, height: 1.32) ??
        const TextStyle(fontSize: 13.5, height: 1.32);

    final mainWidgets = _renderBlockChildren(
      context,
      mainNodes,
      baseStyle: baseStyle,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ...mainWidgets,
        if (hasQuote) ...[
          const SizedBox(height: AppLayout.spacingSm),
          ValueListenableBuilder<bool>(
            valueListenable: _quoteExpanded,
            builder: (context, expanded, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _quoteExpanded.value = !expanded,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Icon(
                          Icons.more_horiz,
                          size: 16,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  if (expanded) ...[
                    const SizedBox(height: AppLayout.spacingSm),
                    Container(
                      padding: const EdgeInsets.only(left: AppLayout.spacingSm),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: colorScheme.outlineVariant,
                            width: 2.5,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: _renderBlockChildren(
                          context,
                          quoteNodes,
                          baseStyle:
                              theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                height: 1.4,
                              ) ??
                              baseStyle,
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  static ({String mainHtml, String? quoteHtml}) _splitHtmlQuote(String raw) {
    final gmailQuote = RegExp(
      r'''<div[^>]+class\s*=\s*["'][^"']*gmail_quote[^"']*["'][^>]*>''',
      caseSensitive: false,
    ).firstMatch(raw);
    if (gmailQuote != null && gmailQuote.start > 0) {
      return (
        mainHtml: raw.substring(0, gmailQuote.start),
        quoteHtml: raw.substring(gmailQuote.start),
      );
    }

    final blockquoteCite = RegExp(
      r'''<blockquote\b[^>]*>''',
      caseSensitive: false,
    ).firstMatch(raw);
    if (blockquoteCite != null && blockquoteCite.start > 0) {
      final before = EmailBodyFormatter.parse(
        html: raw.substring(0, blockquoteCite.start),
      ).mainBody;
      if (before.trim().isNotEmpty) {
        return (
          mainHtml: raw.substring(0, blockquoteCite.start),
          quoteHtml: raw.substring(blockquoteCite.start),
        );
      }
    }

    return (mainHtml: raw, quoteHtml: null);
  }

  static const Set<String> _blockTags = <String>{
    'p',
    'div',
    'section',
    'article',
    'header',
    'footer',
    'main',
    'aside',
    'blockquote',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'ul',
    'ol',
    'li',
    'table',
    'thead',
    'tbody',
    'tfoot',
    'tr',
    'pre',
    'hr',
  };

  List<Widget> _renderBlockChildren(
    BuildContext context,
    List<_HtmlNode> nodes, {
    required TextStyle baseStyle,
    bool hasBgContext = false,
  }) {
    final widgets = <Widget>[];
    final inlineBuffer = <_HtmlNode>[];

    void flushInline() {
      if (inlineBuffer.isEmpty) return;
      final spans = _buildInlineSpans(
        context,
        inlineBuffer,
        style: baseStyle,
        hasBgContext: hasBgContext,
      );
      inlineBuffer.clear();
      if (_hasMeaningfulSpans(spans)) {
        final trimmedSpans = _trimEdgeWhitespace(spans);
        widgets.add(
          Text.rich(TextSpan(style: baseStyle, children: trimmedSpans)),
        );
      }
    }

    for (final node in nodes) {
      if (node is _HtmlTextNode) {
        inlineBuffer.add(node);
        continue;
      }
      final el = node as _HtmlElementNode;
      if (el.tag == 'img') {
        flushInline();
        final imgWidget = _buildImageWidget(context, el);
        if (imgWidget != null) {
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: imgWidget,
            ),
          );
        }
        continue;
      }

      if (_blockTags.contains(el.tag) || _containsBlockChild(el)) {
        flushInline();
        final block = _renderBlockElement(
          context,
          el,
          baseStyle: baseStyle,
          hasBgContext: hasBgContext,
        );
        if (block != null) {
          widgets.add(block);
        }
      } else {
        inlineBuffer.add(el);
      }
    }
    flushInline();
    return widgets;
  }

  bool _containsBlockChild(_HtmlElementNode el) {
    for (final child in el.children) {
      if (child is _HtmlElementNode) {
        if (_blockTags.contains(child.tag) ||
            child.tag == 'img' ||
            _containsBlockChild(child)) {
          return true;
        }
      }
    }
    return false;
  }

  Widget? _renderBlockElement(
    BuildContext context,
    _HtmlElementNode el, {
    required TextStyle baseStyle,
    bool hasBgContext = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final elCss = _resolveElementCss(el);
    final nextBgContext =
        hasBgContext || _parseCssBackgroundColor(elCss, el.attributes) != null;

    switch (el.tag) {
      case 'hr':
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: AppLayout.spacingSm),
          child: Divider(height: 1),
        );
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
        final delta = switch (el.tag) {
          'h1' => 6.0,
          'h2' => 4.0,
          'h3' => 2.5,
          _ => 1.0,
        };
        final headingStyle = _applyElementStyle(
          context,
          el,
          baseStyle.copyWith(
            fontSize: (baseStyle.fontSize ?? 14) + delta,
            fontWeight: FontWeight.w700,
          ),
          hasBgContext: nextBgContext,
        );
        final children = _renderBlockChildren(
          context,
          el.children,
          baseStyle: headingStyle,
          hasBgContext: nextBgContext,
        );
        if (children.isEmpty) return null;
        return _wrapWithCssBox(
          context,
          el,
          Column(
            crossAxisAlignment: _crossAxisForAlign(elCss, el.attributes),
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
          defaultMargin: const EdgeInsets.only(top: 6, bottom: 4),
        );
      case 'blockquote':
        final children = _renderBlockChildren(
          context,
          el.children,
          baseStyle: baseStyle.copyWith(color: colorScheme.onSurfaceVariant),
        );
        if (children.isEmpty) return null;
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.only(left: AppLayout.spacingSm),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: colorScheme.outlineVariant, width: 2.5),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
        );
      case 'pre':
        final rawText = _collectPlainText(el);
        if (rawText.trim().isEmpty) return null;
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(AppLayout.spacingSm),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(AppLayout.radiusSm),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SelectableText(
              rawText,
              style: baseStyle.copyWith(
                fontFamily: 'monospace',
                fontSize: 12.5,
              ),
            ),
          ),
        );
      case 'ul':
      case 'ol':
        final items = el.children
            .whereType<_HtmlElementNode>()
            .where((c) => c.tag == 'li')
            .toList(growable: false);
        if (items.isEmpty) {
          final fallback = _renderBlockChildren(
            context,
            el.children,
            baseStyle: baseStyle,
          );
          if (fallback.isEmpty) return null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: fallback,
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 20,
                        child: Text(
                          el.tag == 'ol' ? '${i + 1}.' : '•',
                          style: baseStyle.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: _renderBlockChildren(
                            context,
                            items[i].children,
                            baseStyle: baseStyle,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      case 'table':
        return _renderTable(
          context,
          el,
          baseStyle: _applyElementStyle(
            context,
            el,
            baseStyle,
            hasBgContext: nextBgContext,
          ),
          hasBgContext: nextBgContext,
        );
      case 'p':
        final children = _renderBlockChildren(
          context,
          el.children,
          baseStyle: _applyElementStyle(
            context,
            el,
            baseStyle,
            hasBgContext: nextBgContext,
          ),
          hasBgContext: nextBgContext,
        );
        if (children.isEmpty) return null;
        return _wrapWithCssBox(
          context,
          el,
          Column(
            crossAxisAlignment: _crossAxisForAlign(elCss, el.attributes),
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
          defaultMargin: const EdgeInsets.only(bottom: 3),
        );
      default:
        final styledBase = _applyElementStyle(
          context,
          el,
          baseStyle,
          hasBgContext: nextBgContext,
        );
        final children = _renderBlockChildren(
          context,
          el.children,
          baseStyle: styledBase,
          hasBgContext: nextBgContext,
        );
        if (children.isEmpty) return null;
        return _wrapWithCssBox(
          context,
          el,
          Column(
            crossAxisAlignment: _crossAxisForAlign(elCss, el.attributes),
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
        );
    }
  }

  static final RegExp _cssWidthPxRegex = RegExp(
    r'(?:^|;)\s*width\s*:\s*(\d+(?:\.\d+)?)\s*px',
    caseSensitive: false,
  );
  static final RegExp _cssWidthPctRegex = RegExp(
    r'(?:^|;)\s*width\s*:\s*(\d+(?:\.\d+)?)\s*%',
    caseSensitive: false,
  );

  double? _parsePxAttrOrStyle(_HtmlElementNode el, String attrName) {
    final attr = el.attributes[attrName]?.trim();
    if (attr != null && attr.isNotEmpty && !attr.endsWith('%')) {
      final parsed = double.tryParse(attr.replaceAll(RegExp(r'[^0-9.]'), ''));
      if (parsed != null && parsed > 0) return parsed;
    }
    final style = el.attributes['style'];
    if (style != null && attrName == 'width') {
      final match = _cssWidthPxRegex.firstMatch(style);
      if (match != null) {
        final parsed = double.tryParse(match.group(1)!);
        if (parsed != null && parsed > 0) return parsed;
      }
    }
    return null;
  }

  double? _parsePctAttrOrStyle(_HtmlElementNode el) {
    final attr = el.attributes['width']?.trim();
    if (attr != null && attr.endsWith('%')) {
      final parsed = double.tryParse(attr.replaceAll('%', '').trim());
      if (parsed != null && parsed > 0 && parsed <= 100) return parsed;
    }
    final style = el.attributes['style'];
    if (style != null) {
      final match = _cssWidthPctRegex.firstMatch(style);
      if (match != null) {
        final parsed = double.tryParse(match.group(1)!);
        if (parsed != null && parsed > 0 && parsed <= 100) return parsed;
      }
    }
    return null;
  }

  _HtmlElementNode? _findFirstImageNode(_HtmlElementNode node) {
    for (final child in node.children) {
      if (child is _HtmlElementNode) {
        if (child.tag == 'img') return child;
        final nested = _findFirstImageNode(child);
        if (nested != null) return nested;
      }
    }
    return null;
  }

  double? _extractCompactCellWidth(_HtmlElementNode cell) {
    final directPx = _parsePxAttrOrStyle(cell, 'width');
    if (directPx != null && directPx > 0 && directPx <= 160) {
      return directPx;
    }
    final textLen = _collectPlainText(cell).trim().length;
    if (textLen <= 2) {
      final img = _findFirstImageNode(cell);
      if (img != null) {
        final imgWidth = _parsePxAttrOrStyle(img, 'width');
        if (imgWidth != null && imgWidth > 0 && imgWidth <= 160) {
          return imgWidth + 8;
        }
        return 112;
      }
    }
    return null;
  }

  Widget? _renderTable(
    BuildContext context,
    _HtmlElementNode tableEl, {
    required TextStyle baseStyle,
    bool hasBgContext = false,
  }) {
    final tableCss = _resolveElementCss(tableEl);
    final tableBg = _parseCssBackgroundColor(tableCss, tableEl.attributes);
    final tableHasBg = hasBgContext || tableBg != null;
    final rows = <_HtmlElementNode>[];
    void collectRows(_HtmlElementNode node) {
      for (final child in node.children) {
        if (child is _HtmlElementNode) {
          if (child.tag == 'tr') {
            rows.add(child);
          } else {
            collectRows(child);
          }
        }
      }
    }

    collectRows(tableEl);
    if (rows.isEmpty) {
      final fallback = _renderBlockChildren(
        context,
        tableEl.children,
        baseStyle: baseStyle,
        hasBgContext: tableHasBg,
      );
      if (fallback.isEmpty) return null;
      return _wrapWithCssBox(
        context,
        tableEl,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: fallback,
        ),
      );
    }

    final renderedRows = <Widget>[];
    for (final row in rows) {
      final cells = row.children
          .whereType<_HtmlElementNode>()
          .where((c) => c.tag == 'td' || c.tag == 'th')
          .toList(growable: false);
      if (cells.isEmpty) continue;

      if (cells.length == 1) {
        final cell = cells.first;
        final cellCss = _resolveElementCss(cell);
        final cellHasBg =
            tableHasBg ||
            _parseCssBackgroundColor(cellCss, cell.attributes) != null;
        final cellStyle = _applyElementStyle(
          context,
          cell,
          cell.tag == 'th'
              ? baseStyle.copyWith(fontWeight: FontWeight.w700)
              : baseStyle,
          hasBgContext: cellHasBg,
        );
        final cellChildren = _renderBlockChildren(
          context,
          cell.children,
          baseStyle: cellStyle,
          hasBgContext: cellHasBg,
        );
        if (cellChildren.isNotEmpty) {
          renderedRows.add(
            _wrapWithCssBox(
              context,
              cell,
              Column(
                crossAxisAlignment: _crossAxisForAlign(
                  cellCss,
                  cell.attributes,
                ),
                mainAxisSize: MainAxisSize.min,
                children: cellChildren,
              ),
            ),
          );
        }
      } else if (cells.length <= 4) {
        final cellWidgets = <Widget>[];
        for (var i = 0; i < cells.length; i++) {
          final cell = cells[i];
          final cellCss = _resolveElementCss(cell);
          final cellHasBg =
              tableHasBg ||
              _parseCssBackgroundColor(cellCss, cell.attributes) != null;
          final cellStyle = _applyElementStyle(
            context,
            cell,
            cell.tag == 'th'
                ? baseStyle.copyWith(fontWeight: FontWeight.w700)
                : baseStyle,
            hasBgContext: cellHasBg,
          );
          final cellChildren = _renderBlockChildren(
            context,
            cell.children,
            baseStyle: cellStyle,
            hasBgContext: cellHasBg,
          );
          final rightPad = i == cells.length - 1 ? 0.0 : 10.0;
          final cellBody = Padding(
            padding: EdgeInsets.only(right: rightPad),
            child: _wrapWithCssBox(
              context,
              cell,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: cellChildren,
              ),
            ),
          );
          final fixedWidth = _extractCompactCellWidth(cell);
          if (fixedWidth != null) {
            cellWidgets.add(
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: fixedWidth + rightPad),
                child: cellBody,
              ),
            );
          } else {
            final pct = _parsePctAttrOrStyle(cell);
            final flex = pct != null ? pct.round().clamp(1, 100) : 1;
            cellWidgets.add(Expanded(flex: flex, child: cellBody));
          }
        }
        final rowHasMiddleAlign = cells.any((cell) {
          final valign = cell.attributes['valign']?.toLowerCase();
          final vStyle = cell.attributes['style']?.toLowerCase() ?? '';
          return valign == 'middle' ||
              vStyle.contains('vertical-align: middle') ||
              vStyle.contains('vertical-align:middle');
        });
        renderedRows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Row(
              crossAxisAlignment: rowHasMiddleAlign
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: cellWidgets,
            ),
          ),
        );
      } else {
        for (final cell in cells) {
          final cellStyle = _applyElementStyle(context, cell, baseStyle);
          renderedRows.addAll(
            _renderBlockChildren(context, cell.children, baseStyle: cellStyle),
          );
        }
      }
    }

    if (renderedRows.isEmpty) return null;
    return _wrapWithCssBox(
      context,
      tableEl,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: renderedRows,
      ),
    );
  }

  List<InlineSpan> _buildInlineSpans(
    BuildContext context,
    List<_HtmlNode> nodes, {
    required TextStyle style,
    String? activeHref,
    bool hasBgContext = false,
  }) {
    final spans = <InlineSpan>[];
    for (final node in nodes) {
      if (node is _HtmlTextNode) {
        final normalized = _normalizeInlineText(node.text);
        if (normalized.isEmpty) continue;
        if (activeHref != null && activeHref.isNotEmpty) {
          final recognizer = _buildLinkRecognizer(context, activeHref);
          spans.add(
            TextSpan(text: normalized, style: style, recognizer: recognizer),
          );
        } else {
          spans.add(TextSpan(text: normalized, style: style));
        }
        continue;
      }

      final el = node as _HtmlElementNode;
      if (el.tag == 'br') {
        spans.add(const TextSpan(text: '\n'));
        continue;
      }
      if (el.tag == 'img') {
        final img = _buildImageWidget(context, el);
        if (img != null) {
          spans.add(WidgetSpan(child: img));
        }
        continue;
      }

      final elCss = _resolveElementCss(el);
      final elBg = _parseCssBackgroundColor(elCss, el.attributes);
      if (el.tag == 'a' &&
          (elBg != null ||
              (elCss['display']?.toLowerCase().contains('inline-block') ??
                  false) ||
              _parseCssBoxInsets(elCss, 'padding') != null)) {
        final ctaLabel = _collectPlainText(
          el,
        ).replaceAll(RegExp(r'\s+'), ' ').trim();
        if (ctaLabel.isNotEmpty) {
          final href = el.attributes['href'] ?? activeHref ?? '';
          final ctaStyle = _applyElementStyle(
            context,
            el,
            style,
            hasBgContext: hasBgContext || elBg != null,
          );
          final radius =
              _parseCssLength(elCss['border-radius'], max: 32) ?? 4.0;
          final pad =
              _parseCssBoxInsets(elCss, 'padding') ??
              const EdgeInsets.symmetric(horizontal: 14, vertical: 10);
          final margin = _parseCssBoxInsets(elCss, 'margin');
          final border = _parseCssBorder(elCss);
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: margin ?? const EdgeInsets.only(top: 4),
                child: Material(
                  color: elBg ?? Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(radius),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: href.trim().isEmpty
                        ? null
                        : () => _handleLinkTap(context, href),
                    child: Container(
                      padding: pad,
                      decoration: BoxDecoration(
                        border: border,
                        borderRadius: BorderRadius.circular(radius),
                      ),
                      child: Text(ctaLabel, style: ctaStyle),
                    ),
                  ),
                ),
              ),
            ),
          );
          continue;
        }
      }

      final nextBg = hasBgContext || elBg != null;
      final nextStyle = _applyElementStyle(
        context,
        el,
        style,
        hasBgContext: nextBg,
      );
      final nextHref = el.tag == 'a' ? el.attributes['href'] : activeHref;
      spans.addAll(
        _buildInlineSpans(
          context,
          el.children,
          style: nextStyle,
          activeHref: nextHref,
          hasBgContext: nextBg,
        ),
      );
    }
    return spans;
  }

  void _handleLinkTap(BuildContext context, String href) {
    final trimmed = href.trim();
    if (trimmed.toLowerCase().startsWith('mailto:')) {
      final email = trimmed.substring(7).split('?').first.trim();
      if (email.isNotEmpty && widget.onEmailTap != null) {
        widget.onEmailTap!(email);
        return;
      }
    }
    Clipboard.setData(ClipboardData(text: trimmed));
    AppSnackBar.showSuccess(context, message: 'Link copied: $trimmed');
  }

  TapGestureRecognizer _buildLinkRecognizer(BuildContext context, String href) {
    final recognizer = TapGestureRecognizer()
      ..onTap = () => _handleLinkTap(context, href);
    _recognizers.add(recognizer);
    return recognizer;
  }

  static const Map<String, Color> _namedColors = <String, Color>{
    'black': Color(0xFF000000),
    'white': Color(0xFFFFFFFF),
    'red': Color(0xFFD32F2F),
    'darkred': Color(0xFF8B0000),
    'green': Color(0xFF2E7D32),
    'darkgreen': Color(0xFF1B5E20),
    'forestgreen': Color(0xFF228B22),
    'limegreen': Color(0xFF32CD32),
    'olive': Color(0xFF808000),
    'teal': Color(0xFF008080),
    'blue': Color(0xFF1565C0),
    'darkblue': Color(0xFF0D47A1),
    'navy': Color(0xFF000080),
    'royalblue': Color(0xFF4169E1),
    'orange': Color(0xFFEF6C00),
    'purple': Color(0xFF6A1B9A),
    'gray': Color(0xFF616161),
    'grey': Color(0xFF616161),
    'silver': Color(0xFFC0C0C0),
  };

  static Map<String, String> _parseCssDeclarations(String? rawStyle) {
    if (rawStyle == null || rawStyle.trim().isEmpty) {
      return const <String, String>{};
    }
    final declarations = <String, String>{};
    for (final part in rawStyle.split(';')) {
      final colonIdx = part.indexOf(':');
      if (colonIdx <= 0) continue;
      final key = part.substring(0, colonIdx).trim().toLowerCase();
      final value = part.substring(colonIdx + 1).trim();
      if (key.isNotEmpty && value.isNotEmpty) {
        declarations[key] = value;
      }
    }
    return declarations;
  }

  static Color? _parseCssColor(String? rawValue) {
    if (rawValue == null) return null;
    final clean = rawValue.replaceAll('!important', '').trim().toLowerCase();
    if (clean.isEmpty) return null;
    final named = _namedColors[clean];
    if (named != null) return named;

    if (clean.startsWith('#')) {
      final hex = clean.substring(1);
      if (hex.length == 3 && RegExp(r'^[0-9a-f]{3}$').hasMatch(hex)) {
        final expanded =
            '${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}';
        return Color(int.parse('FF$expanded', radix: 16));
      }
      if (hex.length == 6 && RegExp(r'^[0-9a-f]{6}$').hasMatch(hex)) {
        return Color(int.parse('FF$hex', radix: 16));
      }
      if (hex.length == 8 && RegExp(r'^[0-9a-f]{8}$').hasMatch(hex)) {
        return Color(int.parse(hex, radix: 16));
      }
      return null;
    }

    final rgbMatch = RegExp(
      r'^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*([0-9.]+))?\s*\)$',
    ).firstMatch(clean);
    if (rgbMatch != null) {
      final r = int.parse(rgbMatch.group(1)!).clamp(0, 255);
      final g = int.parse(rgbMatch.group(2)!).clamp(0, 255);
      final b = int.parse(rgbMatch.group(3)!).clamp(0, 255);
      final aRaw = rgbMatch.group(4);
      final alpha = aRaw == null
          ? 255
          : ((double.tryParse(aRaw) ?? 1.0).clamp(0.0, 1.0) * 255).round();
      return Color.fromARGB(alpha, r, g, b);
    }
    return null;
  }

  static final RegExp _styleBlockRegex = RegExp(
    r'<style\b[^>]*>(.*?)</style>',
    caseSensitive: false,
    dotAll: true,
  );

  static Map<String, Map<String, String>> _parseStyleBlocks(String html) {
    final result = <String, Map<String, String>>{};
    for (final blockMatch in _styleBlockRegex.allMatches(html)) {
      final rawCss = (blockMatch.group(1) ?? '').replaceAll(
        RegExp(r'/\*.*?\*/', dotAll: true),
        '',
      );
      for (final ruleMatch in RegExp(
        r'([^{}]+)\{([^{}]*)\}',
      ).allMatches(rawCss)) {
        final selectorsPart = ruleMatch.group(1)?.trim() ?? '';
        final bodyPart = ruleMatch.group(2)?.trim() ?? '';
        if (selectorsPart.isEmpty || bodyPart.isEmpty) continue;
        final decls = _parseCssDeclarations(bodyPart);
        if (decls.isEmpty) continue;
        for (final rawSel in selectorsPart.split(',')) {
          final sel = rawSel.trim().toLowerCase().replaceAll(
            RegExp(r'\s+'),
            ' ',
          );
          if (sel.isEmpty) continue;
          final targetKey = sel.split(' ').last.split(':').first;
          if (targetKey.isEmpty) continue;
          final merged = result.putIfAbsent(
            targetKey,
            () => <String, String>{},
          );
          merged.addAll(decls);
        }
      }
    }
    return result;
  }

  Map<String, String> _resolveElementCss(_HtmlElementNode el) {
    final merged = <String, String>{};
    void applySelector(String key) {
      final rule = _sheetRules[key];
      if (rule != null) merged.addAll(rule);
    }

    applySelector(el.tag);
    final rawClass = el.attributes['class'];
    if (rawClass != null && rawClass.trim().isNotEmpty) {
      for (final cls in rawClass.trim().toLowerCase().split(RegExp(r'\s+'))) {
        if (cls.isEmpty) continue;
        applySelector('.$cls');
        applySelector('${el.tag}.$cls');
      }
    }
    final rawId = el.attributes['id']?.trim().toLowerCase();
    if (rawId != null && rawId.isNotEmpty) {
      applySelector('#$rawId');
    }
    final inlineCss = _parseCssDeclarations(el.attributes['style']);
    if (inlineCss.isNotEmpty) {
      merged.addAll(inlineCss);
    }
    return merged;
  }

  static double? _parseCssFontSize(String? rawValue, double baseSize) {
    if (rawValue == null) return null;
    final clean = rawValue.replaceAll('!important', '').trim().toLowerCase();
    if (clean.isEmpty) return null;
    final keyword = switch (clean) {
      'xx-small' => 6.0,
      'x-small' => 8.5,
      'small' => 10.5,
      'medium' => 11.5,
      'large' => 14.5,
      'x-large' => 15.5,
      'xx-large' => 16.5,
      'smaller' => (baseSize * 0.85).clamp(8.5, 28.0),
      'larger' => (baseSize * 1.15).clamp(8.5, 28.0),
      _ => null,
    };
    if (keyword != null) return keyword;

    if (clean.endsWith('px')) {
      final v = double.tryParse(clean.substring(0, clean.length - 2).trim());
      return v?.clamp(8.5, 28.0);
    }
    if (clean.endsWith('pt')) {
      final v = double.tryParse(clean.substring(0, clean.length - 2).trim());
      return v == null ? null : (v * 1.333).clamp(8.5, 28.0);
    }
    if (clean.endsWith('%')) {
      final v = double.tryParse(clean.substring(0, clean.length - 1).trim());
      return v == null ? null : (baseSize * v / 100.0).clamp(8.5, 28.0);
    }
    if (clean.endsWith('em') || clean.endsWith('rem')) {
      final numStr = clean.replaceAll(RegExp(r'(rem|em)$'), '').trim();
      final v = double.tryParse(numStr);
      return v == null ? null : (baseSize * v).clamp(8.5, 28.0);
    }
    return null;
  }

  static double? _parseCssLineHeight(String? rawValue, double fontSize) {
    if (rawValue == null) return null;
    final clean = rawValue.replaceAll('!important', '').trim().toLowerCase();
    if (clean.isEmpty || clean == 'normal') return null;
    if (clean.endsWith('px')) {
      final v = double.tryParse(clean.substring(0, clean.length - 2).trim());
      if (v != null && fontSize > 0) return (v / fontSize).clamp(1.05, 1.8);
    }
    if (clean.endsWith('%')) {
      final v = double.tryParse(clean.substring(0, clean.length - 1).trim());
      if (v != null) return (v / 100.0).clamp(1.05, 1.8);
    }
    final mult = double.tryParse(clean);
    if (mult != null) return mult.clamp(1.05, 1.8);
    return null;
  }

  static String? _mapFontFamily(String? rawFamily) {
    if (rawFamily == null || rawFamily.trim().isEmpty) return null;
    final lower = rawFamily.toLowerCase();
    if (lower.contains('courier') ||
        lower.contains('consolas') ||
        lower.contains('monaco') ||
        lower.contains('menlo') ||
        lower.contains('monospace')) {
      return 'monospace';
    }
    if (lower.contains('georgia') ||
        lower.contains('times') ||
        (lower.contains('serif') && !lower.contains('sans-serif'))) {
      return 'serif';
    }
    return null;
  }

  static Color? _parseCssBackgroundColor(
    Map<String, String> css,
    Map<String, String> attrs,
  ) {
    final rawBgColor = css['background-color'] ?? attrs['bgcolor'];
    final direct = _parseCssColor(rawBgColor);
    if (direct != null) return direct;
    final shorthand = css['background'];
    if (shorthand == null || shorthand.trim().isEmpty) return null;
    final directShort = _parseCssColor(shorthand);
    if (directShort != null) return directShort;
    for (final token in shorthand.split(RegExp(r'\s+'))) {
      final parsed = _parseCssColor(token);
      if (parsed != null) return parsed;
    }
    return null;
  }

  static double? _parseCssLength(String? rawValue, {double max = 48.0}) {
    if (rawValue == null) return null;
    final clean = rawValue.replaceAll('!important', '').trim().toLowerCase();
    if (clean.isEmpty || clean == 'auto') return null;
    if (clean == '0') return 0.0;
    if (clean.endsWith('px')) {
      final v = double.tryParse(clean.substring(0, clean.length - 2).trim());
      return v?.clamp(0.0, max);
    }
    if (clean.endsWith('pt')) {
      final v = double.tryParse(clean.substring(0, clean.length - 2).trim());
      return v == null ? null : (v * 1.333).clamp(0.0, max);
    }
    final plain = double.tryParse(clean);
    return plain?.clamp(0.0, max);
  }

  static EdgeInsets? _parseCssBoxInsets(Map<String, String> css, String prop) {
    final shorthand = css[prop];
    double top = 0, right = 0, bottom = 0, left = 0;
    var hasAny = false;
    if (shorthand != null && shorthand.trim().isNotEmpty) {
      final tokens = shorthand
          .replaceAll('!important', '')
          .trim()
          .split(RegExp(r'\s+'))
          .map((t) => _parseCssLength(t, max: 32.0))
          .whereType<double>()
          .toList(growable: false);
      if (tokens.length == 1) {
        top = right = bottom = left = tokens[0];
        hasAny = true;
      } else if (tokens.length == 2) {
        top = bottom = tokens[0];
        right = left = tokens[1];
        hasAny = true;
      } else if (tokens.length == 3) {
        top = tokens[0];
        right = left = tokens[1];
        bottom = tokens[2];
        hasAny = true;
      } else if (tokens.length >= 4) {
        top = tokens[0];
        right = tokens[1];
        bottom = tokens[2];
        left = tokens[3];
        hasAny = true;
      }
    }
    final t = _parseCssLength(css['$prop-top'], max: 32.0);
    final r = _parseCssLength(css['$prop-right'], max: 32.0);
    final b = _parseCssLength(css['$prop-bottom'], max: 32.0);
    final l = _parseCssLength(css['$prop-left'], max: 32.0);
    if (t != null) {
      top = t;
      hasAny = true;
    }
    if (r != null) {
      right = r;
      hasAny = true;
    }
    if (b != null) {
      bottom = b;
      hasAny = true;
    }
    if (l != null) {
      left = l;
      hasAny = true;
    }
    if (!hasAny) return null;
    return EdgeInsets.fromLTRB(left, top, right, bottom);
  }

  static Border? _parseCssBorder(Map<String, String> css) {
    final raw = css['border'];
    if (raw == null || raw.trim().isEmpty) return null;
    final lower = raw.toLowerCase();
    if (lower == 'none' || lower.startsWith('0 ')) return null;
    double width = 1.0;
    Color color = const Color(0xFFD0D7DE);
    for (final token in raw.split(RegExp(r'\s+'))) {
      final len = _parseCssLength(token, max: 6.0);
      if (len != null && len > 0) {
        width = len;
        continue;
      }
      final parsedColor = _parseCssColor(token);
      if (parsedColor != null) {
        color = parsedColor;
      }
    }
    return Border.all(color: color, width: width);
  }

  static CrossAxisAlignment _crossAxisForAlign(
    Map<String, String> css,
    Map<String, String> attrs,
  ) {
    final align = (css['text-align'] ?? attrs['align'] ?? '')
        .toLowerCase()
        .trim();
    return switch (align) {
      'center' => CrossAxisAlignment.center,
      'right' => CrossAxisAlignment.end,
      _ => CrossAxisAlignment.stretch,
    };
  }

  Widget _wrapWithCssBox(
    BuildContext context,
    _HtmlElementNode el,
    Widget child, {
    EdgeInsets? defaultMargin,
  }) {
    final css = _resolveElementCss(el);
    final bg = _parseCssBackgroundColor(css, el.attributes);
    final padding = _parseCssBoxInsets(css, 'padding');
    final margin = _parseCssBoxInsets(css, 'margin') ?? defaultMargin;
    final radius = _parseCssLength(css['border-radius'], max: 32.0) ?? 0.0;
    final border = _parseCssBorder(css);
    final align = (css['text-align'] ?? el.attributes['align'] ?? '')
        .toLowerCase()
        .trim();

    if (bg == null &&
        padding == null &&
        margin == null &&
        radius <= 0 &&
        border == null &&
        align != 'center') {
      return child;
    }

    return Container(
      margin: margin,
      padding: padding,
      alignment: align == 'center' ? Alignment.center : null,
      clipBehavior: radius > 0 ? Clip.antiAlias : Clip.none,
      decoration: (bg != null || radius > 0 || border != null)
          ? BoxDecoration(
              color: bg,
              borderRadius: radius > 0 ? BorderRadius.circular(radius) : null,
              border: border,
            )
          : null,
      child: child,
    );
  }

  TextStyle _applyElementStyle(
    BuildContext context,
    _HtmlElementNode el,
    TextStyle base, {
    bool hasBgContext = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    var next = base;
    switch (el.tag) {
      case 'b':
      case 'strong':
        next = next.copyWith(fontWeight: FontWeight.w700);
      case 'i':
      case 'em':
      case 'cite':
        next = next.copyWith(fontStyle: FontStyle.italic);
      case 'u':
      case 'ins':
        next = next.copyWith(decoration: TextDecoration.underline);
      case 's':
      case 'strike':
      case 'del':
        next = next.copyWith(decoration: TextDecoration.lineThrough);
      case 'code':
      case 'kbd':
      case 'samp':
        next = next.copyWith(fontFamily: 'monospace');
      case 'a':
        next = next.copyWith(
          color: colorScheme.primary,
          decoration: TextDecoration.underline,
          decorationColor: colorScheme.primary,
          decorationThickness: 0.7,
        );
    }

    if (el.tag == 'font') {
      final fontColor = _parseCssColor(el.attributes['color']);
      if (fontColor != null &&
          !(isDark && fontColor.computeLuminance() < 0.08)) {
        next = next.copyWith(
          color: fontColor,
          decorationColor: fontColor,
          // Preserve explicit <font color> inside links without heavy underline.
          decoration: base.decoration == TextDecoration.underline
              ? TextDecoration.none
              : next.decoration,
        );
      }
      final rawFontSize = el.attributes['size']?.trim() ?? '';
      if (rawFontSize.isNotEmpty) {
        final delta = int.tryParse(rawFontSize);
        if (delta != null) {
          final level =
              (rawFontSize.startsWith('+') || rawFontSize.startsWith('-'))
              ? (3 + delta).clamp(1, 7)
              : delta.clamp(1, 7);
          const sizes = <int, double>{
            1: 9.5,
            2: 11.5,
            3: 13.5,
            4: 15.0,
            5: 17.5,
            6: 21.0,
            7: 25.0,
          };
          final mapped = sizes[level];
          if (mapped != null) {
            next = next.copyWith(
              fontSize: mapped,
              height: mapped <= 12.0 ? 1.24 : next.height,
            );
          }
        }
      }
      final mappedFace = _mapFontFamily(el.attributes['face']);
      if (mappedFace != null) {
        next = next.copyWith(fontFamily: mappedFace);
      }
    }

    final css = _resolveElementCss(el);
    if (css.isNotEmpty) {
      final fontShorthand = css['font'];
      if (fontShorthand != null && fontShorthand.isNotEmpty) {
        final sizeMatch = RegExp(
          r'(\d+(?:\.\d+)?(?:px|pt|em|rem|%))',
          caseSensitive: false,
        ).firstMatch(fontShorthand);
        if (sizeMatch != null) {
          final parsed = _parseCssFontSize(
            sizeMatch.group(1),
            next.fontSize ?? 13.5,
          );
          if (parsed != null) {
            next = next.copyWith(
              fontSize: parsed,
              height: parsed <= 12.0 ? 1.24 : next.height,
            );
          }
        }
        if (fontShorthand.toLowerCase().contains('bold')) {
          next = next.copyWith(fontWeight: FontWeight.w700);
        }
        if (fontShorthand.toLowerCase().contains('italic')) {
          next = next.copyWith(fontStyle: FontStyle.italic);
        }
        final mappedFamily = _mapFontFamily(fontShorthand);
        if (mappedFamily != null) {
          next = next.copyWith(fontFamily: mappedFamily);
        }
      }

      final weight = css['font-weight']?.toLowerCase();
      if (weight != null) {
        if (weight.contains('bold') ||
            weight.contains('700') ||
            weight.contains('800') ||
            weight.contains('900')) {
          next = next.copyWith(fontWeight: FontWeight.w700);
        } else if (weight.contains('600')) {
          next = next.copyWith(fontWeight: FontWeight.w600);
        } else if (weight.contains('500')) {
          next = next.copyWith(fontWeight: FontWeight.w500);
        } else if (weight.contains('normal') || weight.contains('400')) {
          next = next.copyWith(fontWeight: FontWeight.w400);
        }
      }
      final fontStyle = css['font-style']?.toLowerCase();
      if (fontStyle != null && fontStyle.contains('italic')) {
        next = next.copyWith(fontStyle: FontStyle.italic);
      }
      final decoration = (css['text-decoration'] ?? css['text-decoration-line'])
          ?.toLowerCase();
      if (decoration != null) {
        if (decoration.contains('none')) {
          next = next.copyWith(decoration: TextDecoration.none);
        } else if (decoration.contains('underline')) {
          next = next.copyWith(decoration: TextDecoration.underline);
        } else if (decoration.contains('line-through')) {
          next = next.copyWith(decoration: TextDecoration.lineThrough);
        }
      }
      final cssColor = _parseCssColor(css['color']);
      if (cssColor != null) {
        final hasOwnBg = _parseCssBackgroundColor(css, el.attributes) != null;
        final hasVisibleBg = hasBgContext || hasOwnBg;
        // Avoid dark-on-dark or white-on-white when no backing color exists.
        if (isDark && !hasVisibleBg && cssColor.computeLuminance() < 0.08) {
          next = next.copyWith(color: base.color);
        } else if (!isDark &&
            !hasVisibleBg &&
            cssColor.computeLuminance() > 0.90) {
          next = next.copyWith(color: base.color);
        } else {
          next = next.copyWith(
            color: cssColor,
            decorationColor: cssColor,
            // When inline CSS explicitly styles a child span inside <a>, don't
            // force harsh black/colored underlines unless explicitly requested.
            decoration:
                decoration == null &&
                    el.tag == 'span' &&
                    base.decoration == TextDecoration.underline
                ? TextDecoration.none
                : next.decoration,
          );
        }
      }
      final cssFontSize = _parseCssFontSize(
        css['font-size'],
        next.fontSize ?? 13.5,
      );
      if (cssFontSize != null) {
        next = next.copyWith(
          fontSize: cssFontSize,
          height: cssFontSize <= 12.0 ? 1.24 : next.height,
        );
      }
      final cssLineHeight = _parseCssLineHeight(
        css['line-height'],
        next.fontSize ?? 13.5,
      );
      if (cssLineHeight != null) {
        next = next.copyWith(height: cssLineHeight);
      }
      final mappedCssFamily = _mapFontFamily(css['font-family']);
      if (mappedCssFamily != null) {
        next = next.copyWith(fontFamily: mappedCssFamily);
      }
    }
    return next;
  }

  Widget? _buildImageWidget(BuildContext context, _HtmlElementNode el) {
    final rawSrc = el.attributes['src']?.trim() ?? '';
    if (rawSrc.isEmpty) return null;
    final alt = el.attributes['alt']?.trim();
    final colorScheme = Theme.of(context).colorScheme;

    Uint8List? memoryBytes;
    String? networkUrl;
    EmailAttachmentMeta? matchedAttachment;
    var title = (alt != null && alt.isNotEmpty) ? alt : 'Image';

    if (rawSrc.toLowerCase().startsWith('cid:')) {
      final cid = rawSrc
          .substring(4)
          .replaceAll(RegExp(r'^<|>$'), '')
          .trim()
          .toLowerCase();
      final match = widget.attachments.cast<EmailAttachmentMeta?>().firstWhere(
        (a) =>
            a != null &&
            a.contentId != null &&
            a.contentId!
                    .replaceAll(RegExp(r'^<|>$'), '')
                    .trim()
                    .toLowerCase() ==
                cid,
        orElse: () => null,
      );
      if (match != null) {
        matchedAttachment = match;
        memoryBytes = match.bytes;
        title = match.fileName;
      }
    } else if (rawSrc.toLowerCase().startsWith('data:image/')) {
      final commaIdx = rawSrc.indexOf(',');
      if (commaIdx != -1) {
        final meta = rawSrc.substring(0, commaIdx).toLowerCase();
        final payload = rawSrc.substring(commaIdx + 1);
        if (meta.contains(';base64')) {
          try {
            memoryBytes = base64Decode(payload.replaceAll(RegExp(r'\s+'), ''));
          } catch (_) {}
        }
      }
    } else if (rawSrc.toLowerCase().startsWith('http://') ||
        rawSrc.toLowerCase().startsWith('https://')) {
      networkUrl = rawSrc;
    }

    if (memoryBytes == null && networkUrl == null) {
      if (alt == null || alt.isEmpty) return null;
      return Text(
        '[$alt]',
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
      );
    }

    final explicitWidth = _parsePxAttrOrStyle(el, 'width')?.clamp(24.0, 320.0);
    final explicitHeight = _parsePxAttrOrStyle(
      el,
      'height',
    )?.clamp(24.0, 260.0);

    return GestureDetector(
      onTap: () => widget.onImageTap?.call(
        title: title,
        bytes: memoryBytes,
        imageUrl: networkUrl,
        attachment: matchedAttachment,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppLayout.radiusMd),
        child: Container(
          width: explicitWidth,
          height: explicitHeight,
          constraints: const BoxConstraints(maxHeight: 240),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppLayout.radiusMd),
          ),
          child: memoryBytes != null
              ? Image.memory(
                  memoryBytes,
                  width: explicitWidth,
                  height: explicitHeight,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      _brokenImagePlaceholder(context, alt: title),
                )
              : Image.network(
                  networkUrl!,
                  width: explicitWidth,
                  height: explicitHeight,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return const Padding(
                      padding: EdgeInsets.all(AppLayout.spacingMd),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    );
                  },
                  errorBuilder: (_, _, _) =>
                      _brokenImagePlaceholder(context, alt: title),
                ),
        ),
      ),
    );
  }

  Widget _brokenImagePlaceholder(BuildContext context, {required String alt}) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(AppLayout.spacingSm),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 18,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              alt,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _normalizeInlineText(String raw) {
    final decoded = EmailBodyFormatter.decodeHtmlEntities(raw);
    return decoded.replaceAll(RegExp(r'\s+'), ' ');
  }

  List<InlineSpan> _trimEdgeWhitespace(List<InlineSpan> spans) {
    if (spans.isEmpty) return spans;
    final out = List<InlineSpan>.from(spans);
    if (out.first is TextSpan) {
      final first = out.first as TextSpan;
      if (first.text != null) {
        out[0] = TextSpan(
          text: first.text!.replaceFirst(RegExp(r'^ +'), ''),
          style: first.style,
          recognizer: first.recognizer,
          children: first.children,
        );
      }
    }
    if (out.last is TextSpan) {
      final last = out.last as TextSpan;
      if (last.text != null) {
        out[out.length - 1] = TextSpan(
          text: last.text!.replaceFirst(RegExp(r' +$'), ''),
          style: last.style,
          recognizer: last.recognizer,
          children: last.children,
        );
      }
    }
    return out;
  }

  bool _hasMeaningfulSpans(List<InlineSpan> spans) {
    for (final span in spans) {
      if (span is WidgetSpan) return true;
      if (span is TextSpan) {
        final text = span.text;
        if (text != null && text.trim().isNotEmpty) return true;
        if (span.children != null && _hasMeaningfulSpans(span.children!)) {
          return true;
        }
      }
    }
    return false;
  }

  String _collectPlainText(_HtmlNode node) {
    if (node is _HtmlTextNode) {
      return EmailBodyFormatter.decodeHtmlEntities(node.text);
    }
    final el = node as _HtmlElementNode;
    if (el.tag == 'br') return '\n';
    return el.children.map(_collectPlainText).join();
  }
}

sealed class _HtmlNode {
  const _HtmlNode();
}

class _HtmlTextNode extends _HtmlNode {
  const _HtmlTextNode(this.text);
  final String text;
}

class _HtmlElementNode extends _HtmlNode {
  _HtmlElementNode({required this.tag, required this.attributes});

  final String tag;
  final Map<String, String> attributes;
  final List<_HtmlNode> children = <_HtmlNode>[];
}

abstract final class _HtmlParser {
  static const Set<String> _voidTags = <String>{
    'br',
    'hr',
    'img',
    'meta',
    'link',
    'input',
    'wbr',
    'col',
    'area',
    'base',
    'embed',
    'param',
    'source',
    'track',
  };

  static const Set<String> _ignoredTags = <String>{
    'head',
    'style',
    'script',
    'noscript',
    'title',
    'svg',
  };

  static final RegExp _tagRegex = RegExp(r'<!--.*?-->|<[^>]+>', dotAll: true);

  static final RegExp _attrRegex = RegExp(
    r'''([a-zA-Z0-9_:-]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?''',
  );

  static List<_HtmlNode> parse(String html) {
    final root = _HtmlElementNode(tag: 'root', attributes: const {});
    final stack = <_HtmlElementNode>[root];
    var ignoredDepth = 0;
    var cursor = 0;

    for (final match in _tagRegex.allMatches(html)) {
      if (match.start > cursor && ignoredDepth == 0) {
        stack.last.children.add(
          _HtmlTextNode(html.substring(cursor, match.start)),
        );
      }
      cursor = match.end;

      final token = match.group(0)!;
      if (token.startsWith('<!--') || token.startsWith('<!')) {
        continue;
      }

      final inner = token.substring(1, token.length - 1).trim();
      if (inner.isEmpty) continue;

      if (inner.startsWith('/')) {
        final closingTag = inner
            .substring(1)
            .trim()
            .split(RegExp(r'\s+'))
            .first
            .toLowerCase();
        if (_ignoredTags.contains(closingTag)) {
          if (ignoredDepth > 0) ignoredDepth--;
          continue;
        }
        if (ignoredDepth > 0) continue;
        for (var i = stack.length - 1; i > 0; i--) {
          if (stack[i].tag == closingTag) {
            stack.removeRange(i, stack.length);
            break;
          }
        }
        continue;
      }

      final selfClosing = inner.endsWith('/');
      final cleanInner = selfClosing
          ? inner.substring(0, inner.length - 1).trim()
          : inner;
      final spaceIdx = cleanInner.indexOf(RegExp(r'\s'));
      final tagName =
          (spaceIdx == -1 ? cleanInner : cleanInner.substring(0, spaceIdx))
              .toLowerCase();
      if (tagName.isEmpty) continue;

      if (_ignoredTags.contains(tagName)) {
        if (!selfClosing) ignoredDepth++;
        continue;
      }
      if (ignoredDepth > 0) continue;

      final attrPart = spaceIdx == -1 ? '' : cleanInner.substring(spaceIdx + 1);
      final attrs = <String, String>{};
      for (final attrMatch in _attrRegex.allMatches(attrPart)) {
        final key = attrMatch.group(1)!.toLowerCase();
        final value =
            attrMatch.group(2) ??
            attrMatch.group(3) ??
            attrMatch.group(4) ??
            '';
        attrs[key] = EmailBodyFormatter.decodeHtmlEntities(value);
      }

      final el = _HtmlElementNode(tag: tagName, attributes: attrs);
      stack.last.children.add(el);
      if (!selfClosing && !_voidTags.contains(tagName)) {
        stack.add(el);
      }
    }

    if (cursor < html.length && ignoredDepth == 0) {
      stack.last.children.add(_HtmlTextNode(html.substring(cursor)));
    }

    return root.children;
  }
}
