import 'dart:async';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/services/legal_documents/legal_document.dart';
import 'package:web_dex/services/legal_documents/legal_documents_repository.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';

/// Right to left only when the text itself is in a right-to-left script.
TextDirection legalTextDirection(String text) =>
    RegExp('[\u0590-\u08FF]').hasMatch(text)
    ? TextDirection.rtl
    : TextDirection.ltr;

/// The markdown without its first line when that line is a top heading.
String withoutLeadingTitle(String markdown) {
  final text = markdown.trimLeft();
  if (!text.startsWith('# ')) return markdown;
  final end = text.indexOf('\n');
  return end == -1 ? '' : text.substring(end + 1).trimLeft();
}

/// Height for a legal text inside a dialog: two thirds of the window, but
/// always leaving room for the dialog's own padding, title and button, so
/// the top of the text is never cut off.
double legalDialogBodyHeight(BuildContext context) {
  final height = MediaQuery.of(context).size.height;
  final fitted = height - 280;
  final preferred = height * 2 / 3;
  final value = fitted < preferred ? fitted : preferred;
  return value < 200 ? 200 : value;
}

class LegalDocumentView extends StatefulWidget {
  const LegalDocumentView({
    super.key,
    required this.document,
    this.padding = const EdgeInsets.all(16),
    this.scrollable = false,
    this.hideLeadingTitle = false,
  });

  final LegalDocumentType document;
  final EdgeInsetsGeometry padding;
  final bool scrollable;

  /// Leaves out the document's own first heading, for dialogs that show a
  /// translated title above the text.
  final bool hideLeadingTitle;

  @override
  State<LegalDocumentView> createState() => _LegalDocumentViewState();
}

class _LegalDocumentViewState extends State<LegalDocumentView> {
  final ScrollController _scrollController = ScrollController();
  int _requestId = 0;
  LegalDocumentContent? _content;
  Object? _loadingError;
  bool _isRefreshing = false;

  String? _languageCode;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Load on first build, and again when the app language changes.
    final code =
        EasyLocalization.of(context)?.locale.languageCode ??
        Localizations.maybeLocaleOf(context)?.languageCode;
    if (_requestId == 0 || code != _languageCode) {
      _languageCode = code;
      _loadDocument();
    }
  }

  @override
  void didUpdateWidget(covariant LegalDocumentView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.document != widget.document) {
      _loadDocument();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_content == null) {
      if (_loadingError != null) {
        return Padding(
          padding: widget.padding,
          child: Text(
            LocaleKeys.legalDocumentLoadError.tr(),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        );
      }

      return const Center(child: CircularProgressIndicator());
    }

    final markdown = Padding(
      padding: widget.padding,
      // Right to left only for a Hebrew or Arabic text, so the English text
      // keeps its punctuation at the end of each sentence in any app language.
      child: Directionality(
        textDirection: legalTextDirection(_content!.markdown),
        child: MarkdownBody(
          data: widget.hideLeadingTitle
              ? withoutLeadingTitle(_content!.markdown)
              : _content!.markdown,
          selectable: true,
          // The files wrap lines at 80 characters; join them so text reflows
          // to the window width instead of breaking mid-sentence.
          softLineBreak: false,
          styleSheet: _buildStyleSheet(context),
          onTapLink: (_, String? href, __) {
            if (href == null || href.isEmpty) return;
            unawaited(launchUrlString(href));
          },
        ),
      ),
    );

    final Widget body = widget.scrollable
        ? DexScrollbar(
            scrollController: _scrollController,
            child: SingleChildScrollView(
              controller: _scrollController,
              child: markdown,
            ),
          )
        : markdown;

    if (!widget.scrollable) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isRefreshing) const LinearProgressIndicator(minHeight: 2),
          if (_isRefreshing) const SizedBox(height: 12),
          body,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isRefreshing) const LinearProgressIndicator(minHeight: 2),
        if (_isRefreshing) const SizedBox(height: 12),
        Expanded(child: body),
      ],
    );
  }

  MarkdownStyleSheet _buildStyleSheet(BuildContext context) {
    final base = MarkdownStyleSheet.fromTheme(Theme.of(context));
    final linkStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.primary,
      decoration: TextDecoration.underline,
      decorationColor: Theme.of(context).colorScheme.primary,
    );

    final textTheme = Theme.of(context).textTheme;
    final body = textTheme.bodyMedium?.copyWith(height: 1.5);

    // Same heading and body sizes as the AuTrade help screens.
    return base.copyWith(
      a: linkStyle,
      p: body,
      listBullet: body,
      h1: textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: autradeHeadingColor(context),
      ),
      h2: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      h3: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      h2Padding: const EdgeInsets.only(top: 18),
      h3Padding: const EdgeInsets.only(top: 12),
      // Disclaimers are written as quotes ("> ...") and shown bold inside a
      // gold frame, in normal sentence case.
      blockquote: body?.copyWith(fontWeight: FontWeight.w700),
      blockquotePadding: const EdgeInsets.all(14),
      blockquoteDecoration: BoxDecoration(
        color: autradeGold.withValues(alpha: 0.08),
        border: Border.all(color: autradeHeadingColor(context), width: 1.5),
        borderRadius: BorderRadius.circular(10),
      ),
    );
  }

  Future<void> _loadDocument() async {
    final requestId = ++_requestId;
    setState(() {
      _loadingError = null;
      _content = null;
      _isRefreshing = false;
    });

    final repository = context.read<LegalDocumentsRepository>();

    try {
      final initialContent = await repository.loadPreferredContent(
        widget.document,
        languageCode: _languageCode,
      );
      if (!mounted || requestId != _requestId) return;

      setState(() {
        _content = initialContent;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;

      setState(() {
        _loadingError = error;
      });
      return;
    }

    if (!mounted || requestId != _requestId) return;

    setState(() {
      _isRefreshing = true;
    });

    final refreshedContent = await repository.refreshFromRemote(
      widget.document,
    );
    if (!mounted || requestId != _requestId) return;

    setState(() {
      _isRefreshing = false;
      if (refreshedContent != null) {
        _content = refreshedContent;
      }
    });
  }
}
