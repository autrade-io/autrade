import 'package:easy_localization/easy_localization.dart';
import 'package:feedback/feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/bloc/feedback_form/feedback_form_bloc.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/services/feedback/feedback_models.dart';
import 'package:web_dex/shared/constants.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';

/// The report form under the screenshot: a bug report or a suggestion, the
/// text, and an optional email for an answer. It warns never to send a
/// recovery phrase and says what a report contains.
class CustomFeedbackForm extends StatelessWidget {
  const CustomFeedbackForm({super.key, required this.scrollController});

  final ScrollController? scrollController;

  static FeedbackBuilder get feedbackBuilder =>
      (context, onSubmit, scrollController) => BlocProvider(
        create: (_) => FeedbackFormBloc(onSubmit),
        child: CustomFeedbackForm(scrollController: scrollController),
      );

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FeedbackFormBloc, FeedbackFormState>(
      builder: (context, state) {
        // final theme = Theme.of(context); // Unused here; section widgets read theme directly
        final isLoading = state.status == FeedbackFormStatus.submitting;
        final formValid = state.isValid && !isLoading;
        final submitLabel = LocaleKeys.send.tr();

        return Form(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    if (scrollController != null)
                      const FeedbackSheetDragHandle(),
                    _ScrollableFormContent(
                      scrollController: scrollController,
                      topPadding: scrollController != null ? 20.0 : 0.0,
                      children: [
                        // One line, so the text field stays in view.
                        Row(
                          key: const Key('report-seed-warning'),
                          children: [
                            const Icon(
                              Icons.lock_outline,
                              size: 16,
                              color: autradeGoldDeep,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                LocaleKeys.auiReportSeedWarning.tr(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _SectionTitle(
                          title: LocaleKeys.feedbackFormKindQuestion.tr(),
                        ),
                        const SizedBox(height: 4),
                        _FeedbackTypeDropdown(
                          isLoading: isLoading,
                          selected: state.feedbackType,
                        ),

                        const SizedBox(height: 8),
                        _MessageField(
                          isLoading: isLoading,
                          errorText: state.feedbackTextError,
                        ),

                        const SizedBox(height: 8),
                        _SectionTitle(
                          title: LocaleKeys.feedbackFormContactOptional.tr(),
                        ),
                        const SizedBox(height: 4),
                        _EmailField(
                          isLoading: isLoading,
                          selectedMethod: state.contactMethod,
                          contactError: state.contactDetailsError,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          LocaleKeys.auiReportCoinsHelp.tr(),
                          key: const Key('report-coins-help'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          LocaleKeys.auiReportPrivacy.tr(),
                          key: const Key('report-privacy'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: _ActionsRow(
                  isLoading: isLoading,
                  isFormValid: formValid,
                  submitLabel: submitLabel,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ScrollableFormContent extends StatelessWidget {
  const _ScrollableFormContent({
    required this.scrollController,
    required this.topPadding,
    required this.children,
  });

  final ScrollController? scrollController;
  final double topPadding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: Scrollbar(
        controller: scrollController,
        thumbVisibility: true,
        child: ListView(
          controller: scrollController,
          padding: EdgeInsets.fromLTRB(16, topPadding, 16, 0),
          children: children,
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(title, style: theme.textTheme.titleMedium);
  }
}

class _FeedbackTypeDropdown extends StatelessWidget {
  const _FeedbackTypeDropdown({
    required this.isLoading,
    required this.selected,
  });

  final bool isLoading;
  final FeedbackType? selected;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<FeedbackType>(
      autofocus: true,
      isExpanded: true,
      initialValue: selected,
      decoration: InputDecoration(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      validator: (value) =>
          value == null ? LocaleKeys.feedbackSelectTypeValidation.tr() : null,
      items: reportTypes
          .map(
            (type) => DropdownMenuItem<FeedbackType>(
              value: type,
              child: Text(reportTypeLabel(type)),
            ),
          )
          .toList(),
      onChanged: isLoading
          ? null
          : (feedbackType) => context.read<FeedbackFormBloc>().add(
              FeedbackFormTypeChanged(feedbackType),
            ),
    );
  }
}

class _MessageField extends StatelessWidget {
  const _MessageField({required this.isLoading, required this.errorText});

  final bool isLoading;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return UiTextFormField(
      maxLines: null,
      maxLength: feedbackMaxLength,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      enabled: !isLoading,
      labelText: LocaleKeys.feedbackFormDescribeTitle.tr(),
      hintText: LocaleKeys.feedbackFormMessageHint.tr(),
      errorText: errorText,
      validationMode: InputValidationMode.eager,
      onChanged: (value) => context.read<FeedbackFormBloc>().add(
        FeedbackFormMessageChanged(value ?? ''),
      ),
    );
  }
}

/// The report types AuTrade takes: a bug report or a suggestion.
const List<FeedbackType> reportTypes = [
  FeedbackType.bugReport,
  FeedbackType.featureRequest,
];

/// The label of a report type in the form.
String reportTypeLabel(FeedbackType type) => type == FeedbackType.featureRequest
    ? LocaleKeys.auiReportSuggestion.tr()
    : LocaleKeys.feedbackFormBugReport.tr();

/// An optional email address for an answer. Email is the only contact way.
class _EmailField extends StatelessWidget {
  const _EmailField({
    required this.isLoading,
    required this.selectedMethod,
    required this.contactError,
  });

  final bool isLoading;
  final ContactMethod? selectedMethod;
  final String? contactError;

  @override
  Widget build(BuildContext context) {
    return UiTextFormField(
      key: const Key('report-email'),
      enabled: !isLoading,
      maxLength: contactDetailsMaxLength,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      hintText: LocaleKeys.feedbackFormEmailHint.tr(),
      errorText: contactError,
      validationMode: InputValidationMode.eager,
      onChanged: (value) {
        final bloc = context.read<FeedbackFormBloc>();
        final text = value ?? '';
        bloc.add(
          FeedbackFormContactMethodChanged(
            text.trim().isEmpty ? null : ContactMethod.email,
          ),
        );
        bloc.add(FeedbackFormContactDetailsChanged(text));
      },
    );
  }
}

class _ActionsRow extends StatelessWidget {
  const _ActionsRow({
    required this.isLoading,
    required this.isFormValid,
    required this.submitLabel,
  });

  final bool isLoading;
  final bool isFormValid;
  final String submitLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (isLoading)
          const Padding(
            padding: EdgeInsets.only(right: 16.0),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.0),
            ),
          ),
        TextButton(
          onPressed: isLoading ? null : () => BetterFeedback.of(context).hide(),
          child: Text(LocaleKeys.cancel.tr()),
        ),
        const SizedBox(width: 16),
        FilledButton.icon(
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
          ),
          onPressed: isFormValid
              ? () => context.read<FeedbackFormBloc>().add(
                  const FeedbackFormSubmitted(),
                )
              : null,
          label: Text(submitLabel),
          icon: const Icon(Icons.send),
        ),
      ],
    );
  }
}
